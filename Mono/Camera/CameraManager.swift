import AVFoundation
import Observation
import UIKit

enum FlashSetting: String, CaseIterable {
    case off, on, auto

    var avMode: AVCaptureDevice.FlashMode {
        switch self {
        case .off: return .off
        case .on: return .on
        case .auto: return .auto
        }
    }

    var symbol: String {
        switch self {
        case .off: return "bolt.slash"
        case .on: return "bolt.fill"
        case .auto: return "bolt.badge.automatic"
        }
    }

    var next: FlashSetting {
        let all = FlashSetting.allCases
        return all[(all.firstIndex(of: self)! + 1) % all.count]
    }
}

enum CameraAuthorization { case unknown, authorized, denied }

struct CapturedPhoto: Identifiable {
    let id = UUID()
    let processedData: Data
    let aspect: AspectRatio
}

enum CapabilityProbe {
    static func probe(device: AVCaptureDevice?, output: AVCapturePhotoOutput) -> DeviceCapabilities {
        guard let d = device else { return .none }
        let isFront = d.position == .front
        let hasUltraWide = d.constituentDevices.contains { $0.deviceType == .builtInUltraWideCamera }
        let factors = d.virtualDeviceSwitchOverVideoZoomFactors.map { CGFloat($0.doubleValue) }
        let dims = largest(d.activeFormat.supportedMaxPhotoDimensions)
        let base = hasUltraWide ? (factors.first ?? 1) : 1
        let lower = d.minAvailableVideoZoomFactor
        let upper = max(lower, min(d.maxAvailableVideoZoomFactor, base * 10))
        return DeviceCapabilities(
            hasCamera: true,
            chips: LensChipBuilder.chips(hasUltraWide: hasUltraWide, switchOverFactors: factors,
                                         mainSensorPixels: dims.map { Int($0.width) * Int($0.height) } ?? 0,
                                         isFront: isFront),
            supportsProRAW: output.isAppleProRAWSupported && !isFront,
            hasFlash: d.hasFlash,
            maxPhotoWidth: Int(dims?.width ?? 0), maxPhotoHeight: Int(dims?.height ?? 0),
            exposureBiasRange: d.minExposureTargetBias...d.maxExposureTargetBias,
            zoomRange: lower...upper,
            supportsFocusPoint: d.isFocusPointOfInterestSupported)
    }

    static func largest(_ dims: [CMVideoDimensions]) -> CMVideoDimensions? {
        dims.max { Int($0.width) * Int($0.height) < Int($1.width) * Int($1.height) }
    }
}

@Observable @MainActor
final class CameraManager: NSObject {
    var capabilities = DeviceCapabilities.none
    var isFront = false
    var zoomFactor: CGFloat = 1
    var exposureBias: Float = 0
    var authorization = CameraAuthorization.unknown
    var lastCapture: CapturedPhoto?
    var errorMessage: String?
    var isCapturing = false

    var flashMode = FlashSetting(rawValue: UserDefaults.standard.string(forKey: AppSettings.flashMode) ?? "") ?? .auto {
        didSet { UserDefaults.standard.set(flashMode.rawValue, forKey: AppSettings.flashMode) }
    }
    var rawEnabled = UserDefaults.standard.bool(forKey: AppSettings.rawEnabled) {
        didSet { UserDefaults.standard.set(rawEnabled, forKey: AppSettings.rawEnabled) }
    }
    var aspect = AspectRatio(rawValue: UserDefaults.standard.string(forKey: AppSettings.aspect) ?? "") ?? .r3x4 {
        didSet {
            UserDefaults.standard.set(aspect.rawValue, forKey: AppSettings.aspect)
            analyzer.setAspect(aspect)
            cancelShot()
        }
    }

    /// "Find the shot": the found frame (normalised preview coordinates) and the next instruction.
    var shotTarget: CGRect?
    var shotGuidance: ShotGuidance?
    var shotPhase: ShotPhase?
    var shotMessage: String?

    enum ShotPhase { case holdSteady, finding, guiding, zooming, ready }

    var isShotActive: Bool { shotPhase != nil }
    @ObservationIgnored private var autoZoomed = false
    @ObservationIgnored private var lockedUpdates = 0
    @ObservationIgnored private var zoomingUntil = Date.distantPast
    @ObservationIgnored private var shotGeneration = 0

    func toggleFindShot() {
        if isShotActive {
            cancelShot()
            return
        }
        shotMessage = nil
        shotPhase = .holdSteady
        shotGeneration += 1
        let generation = shotGeneration
        // A short "hold steady" first, so the scan sees a still frame.
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(700))
            guard let self, self.shotGeneration == generation, self.shotPhase == .holdSteady else { return }
            self.shotPhase = .finding
            self.analyzer.requestFind()
        }
    }

    func cancelShot() {
        analyzer.cancelShot()
        shotPhase = nil
        shotTarget = nil
        shotGuidance = nil
    }

    private func handleShot(_ update: SceneAnalyzer.ShotUpdate) {
        switch update {
        case let .target(rect, guidance):
            // Ignore late updates after a cancel or during "hold steady".
            guard let phase = shotPhase, phase != .holdSteady else { return }
            if phase == .finding { autoZoomed = false; lockedUpdates = 0 }
            shotTarget = rect
            shotGuidance = guidance
            // Locked on: centred and steady for two updates (~0.5 s) → zoom to the frame once per shot.
            if case let .zoomIn(ratio) = guidance, !autoZoomed {
                lockedUpdates += 1
                if lockedUpdates >= 2 {
                    autoZoomed = true
                    zoomingUntil = Date().addingTimeInterval(0.9)
                    setZoom(zoomFactor * ratio, animated: true)
                }
            } else {
                lockedUpdates = 0
            }
            shotPhase = Self.phase(for: guidance, autoZoomed: autoZoomed, zooming: Date() < zoomingUntil)
        case .notFound:
            cancelShot()
            shotMessage = "No clear subject — point at something"
        case .lost:
            cancelShot()
            shotMessage = "Lost the shot. Tap to find again."
        }
    }

    /// After the auto-zoom, still needing zoom means the lens is at its limit: as close as it gets, so ready.
    nonisolated static func phase(for guidance: ShotGuidance, autoZoomed: Bool, zooming: Bool) -> ShotPhase {
        if zooming { return .zooming }
        switch guidance {
        case .ready: return .ready
        case .zoomIn: return autoZoomed ? .ready : .guiding
        case .move, .zoomOut: return .guiding
        }
    }
    var guideEnabled = UserDefaults.standard.bool(forKey: AppSettings.guideEnabled) {
        didSet {
            UserDefaults.standard.set(guideEnabled, forKey: AppSettings.guideEnabled)
            updateGuide()
        }
    }
    var liveHint: Hint = .looksGood
    var liveSubject: CGRect?

    /// Zoom as shown to the user, relative to the 1× lens.
    var displayZoom: CGFloat { zoomFactor / capabilities.baseZoom }

    @ObservationIgnored nonisolated let session = AVCaptureSession()
    @ObservationIgnored nonisolated let photoOutput = AVCapturePhotoOutput()
    @ObservationIgnored nonisolated let videoDataOutput = AVCaptureVideoDataOutput()
    @ObservationIgnored nonisolated private let sessionQueue = DispatchQueue(label: "mono.camera.session")
    @ObservationIgnored private var device: AVCaptureDevice?
    @ObservationIgnored private var configured = false
    @ObservationIgnored private weak var previewLayer: AVCaptureVideoPreviewLayer?
    @ObservationIgnored private(set) var rotationCoordinator: AVCaptureDevice.RotationCoordinator?
    @ObservationIgnored private var rotationObservation: NSKeyValueObservation?
    @ObservationIgnored private var restartedAfterError = false
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored nonisolated let analyzer = SceneAnalyzer()
    /// Mirror of `guideEnabled` readable on the session queue.
    @ObservationIgnored nonisolated(unsafe) private var guideActive = false

    override init() {
        super.init()
        guideActive = guideEnabled
        analyzer.setAspect(aspect)
        analyzer.onLive = { [weak self] hint, subject in
            guard let self, self.guideEnabled else { return }
            self.liveHint = hint
            self.liveSubject = subject
        }
        analyzer.onShot = { [weak self] update in self?.handleShot(update) }
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: .AVCaptureSessionRuntimeError, object: session, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.handleRuntimeError() }
        })
        observers.append(center.addObserver(forName: .AVCaptureSessionInterruptionEnded, object: session, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.resumeRunning() }
        })
    }

    // MARK: Lifecycle

    func start() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            authorization = .authorized
            configureAndRun()
        case .notDetermined:
            Task {
                let granted = await AVCaptureDevice.requestAccess(for: .video)
                authorization = granted ? .authorized : .denied
                if granted { configureAndRun() }
            }
        default:
            authorization = .denied
        }
    }

    func stop() {
        sessionQueue.async { [session] in
            if session.isRunning { session.stopRunning() }
        }
    }

    private func configureAndRun() {
        let front = isFront
        let needsConfig = !configured
        configured = true
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if needsConfig { self.configure(front: front) }
            if self.session.inputs.isEmpty == false && !self.session.isRunning { self.session.startRunning() }
        }
    }

    private func resumeRunning() {
        guard configured else { return }
        sessionQueue.async { [session] in
            if !session.inputs.isEmpty && !session.isRunning { session.startRunning() }
        }
    }

    private func handleRuntimeError() {
        guard !restartedAfterError else {
            errorMessage = "The camera stopped unexpectedly. Close and reopen Mono."
            return
        }
        restartedAfterError = true
        resumeRunning()
    }

    func flip() {
        guard capabilities.hasCamera else { return }
        cancelShot()
        let front = !isFront
        sessionQueue.async { [weak self] in self?.configure(front: front) }
    }

    // MARK: Configuration (session queue)

    nonisolated private static func backDevice() -> AVCaptureDevice? {
        let order: [AVCaptureDevice.DeviceType] = [.builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera, .builtInWideAngleCamera]
        for type in order {
            if let d = AVCaptureDevice.default(type, for: .video, position: .back) { return d }
        }
        return nil
    }

    nonisolated private func configure(front: Bool) {
        let dev = front
            ? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
            : Self.backDevice()

        session.beginConfiguration()
        session.sessionPreset = .photo
        session.inputs.forEach { session.removeInput($0) }
        guard let dev, let input = try? AVCaptureDeviceInput(device: dev), session.canAddInput(input) else {
            session.commitConfiguration()
            Task { @MainActor in self.capabilities = .none }
            return
        }
        session.addInput(input)
        if !session.outputs.contains(photoOutput), session.canAddOutput(photoOutput) {
            session.addOutput(photoOutput)
        }
        if let dims = CapabilityProbe.largest(dev.activeFormat.supportedMaxPhotoDimensions) {
            photoOutput.maxPhotoDimensions = dims
        }
        // ProRAW formats only appear in availableRawPhotoPixelFormatTypes after this is enabled.
        photoOutput.isAppleProRAWEnabled = photoOutput.isAppleProRAWSupported
        analyzer.setDevice(dev)
        configureGuideOutput(front: front)
        session.commitConfiguration()

        let caps = CapabilityProbe.probe(device: dev, output: photoOutput)
        let start = caps.baseZoom
        if (try? dev.lockForConfiguration()) != nil {
            dev.videoZoomFactor = min(max(start, caps.zoomRange.lowerBound), caps.zoomRange.upperBound)
            dev.unlockForConfiguration()
        }
        Task { @MainActor in
            self.device = dev
            self.isFront = front
            self.capabilities = caps
            self.zoomFactor = start
            self.exposureBias = 0
            self.setupRotation()
        }
    }

    /// Adds or removes the analysis output. Call inside begin/commitConfiguration on the session queue.
    nonisolated private func configureGuideOutput(front: Bool) {
        if guideActive {
            if !session.outputs.contains(videoDataOutput), session.canAddOutput(videoDataOutput) {
                session.addOutput(videoDataOutput)
            }
            if let c = videoDataOutput.connection(with: .video) {
                // UI is portrait-only: upright buffers, mirrored like the front preview.
                if c.isVideoRotationAngleSupported(90) { c.videoRotationAngle = 90 }
                if c.isVideoMirroringSupported {
                    c.automaticallyAdjustsVideoMirroring = false
                    c.isVideoMirrored = front
                }
            }
            analyzer.attach(to: videoDataOutput)
        } else {
            if session.outputs.contains(videoDataOutput) { session.removeOutput(videoDataOutput) }
            analyzer.detach(from: videoDataOutput)
        }
    }

    private func updateGuide() {
        guideActive = guideEnabled
        if !guideEnabled {
            cancelShot()
            liveHint = .looksGood
            liveSubject = nil
        }
        guard configured else { return }
        let front = isFront
        sessionQueue.async { [weak self] in
            guard let self, !self.session.inputs.isEmpty else { return }
            self.session.beginConfiguration()
            self.configureGuideOutput(front: front)
            self.session.commitConfiguration()
        }
    }

    // MARK: Preview & rotation

    func attachPreview(_ layer: AVCaptureVideoPreviewLayer) {
        previewLayer = layer
        setupRotation()
    }

    private func setupRotation() {
        guard let device, let layer = previewLayer else { return }
        let coordinator = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: layer)
        rotationCoordinator = coordinator
        layer.connection?.videoRotationAngle = coordinator.videoRotationAngleForHorizonLevelPreview
        rotationObservation = coordinator.observe(\.videoRotationAngleForHorizonLevelPreview, options: [.new]) { [weak layer] c, _ in
            let angle = c.videoRotationAngleForHorizonLevelPreview
            DispatchQueue.main.async { layer?.connection?.videoRotationAngle = angle }
        }
    }

    // MARK: Controls

    func setZoom(_ factor: CGFloat, animated: Bool) {
        let range = capabilities.zoomRange
        let clamped = min(max(factor, range.lowerBound), range.upperBound)
        zoomFactor = clamped
        guard let d = device else { return }
        sessionQueue.async {
            guard (try? d.lockForConfiguration()) != nil else { return }
            if animated {
                d.ramp(toVideoZoomFactor: clamped, withRate: 4)
            } else {
                d.cancelVideoZoomRamp()
                d.videoZoomFactor = clamped
            }
            d.unlockForConfiguration()
        }
    }

    func focus(at devicePoint: CGPoint) {
        exposureBias = 0
        guard let d = device else { return }
        sessionQueue.async {
            guard (try? d.lockForConfiguration()) != nil else { return }
            if d.isFocusPointOfInterestSupported {
                d.focusPointOfInterest = devicePoint
                if d.isFocusModeSupported(.continuousAutoFocus) { d.focusMode = .continuousAutoFocus }
            }
            if d.isExposurePointOfInterestSupported {
                d.exposurePointOfInterest = devicePoint
                if d.isExposureModeSupported(.continuousAutoExposure) { d.exposureMode = .continuousAutoExposure }
            }
            d.setExposureTargetBias(0, completionHandler: nil)
            d.unlockForConfiguration()
        }
    }

    func setExposureBias(_ value: Float) {
        let range = capabilities.exposureBiasRange
        let clamped = min(max(value, range.lowerBound), range.upperBound)
        exposureBias = clamped
        guard let d = device else { return }
        sessionQueue.async {
            guard (try? d.lockForConfiguration()) != nil else { return }
            d.setExposureTargetBias(clamped, completionHandler: nil)
            d.unlockForConfiguration()
        }
    }

    // MARK: Capture

    func capture() {
        guard capabilities.hasCamera, !isCapturing else { return }
        isCapturing = true
        cancelShot()
        let angle = rotationCoordinator?.videoRotationAngleForHorizonLevelCapture
        let useRaw = rawEnabled && capabilities.supportsProRAW
        let flash = capabilities.hasFlash ? flashMode.avMode : .off
        let aspect = self.aspect
        let output = photoOutput

        sessionQueue.async { [weak self] in
            if let angle, let connection = output.connection(with: .video), connection.isVideoRotationAngleSupported(angle) {
                connection.videoRotationAngle = angle
            }
            let hevc = output.availablePhotoCodecTypes.contains(.hevc)
            let processedFormat: [String: Any] = [AVVideoCodecKey: hevc ? AVVideoCodecType.hevc : AVVideoCodecType.jpeg]
            let settings: AVCapturePhotoSettings
            if useRaw, let raw = output.availableRawPhotoPixelFormatTypes.first(where: { AVCapturePhotoOutput.isAppleProRAWPixelFormat($0) }) {
                settings = AVCapturePhotoSettings(rawPixelFormatType: raw, processedFormat: processedFormat)
            } else {
                settings = AVCapturePhotoSettings(format: processedFormat)
            }
            settings.maxPhotoDimensions = output.maxPhotoDimensions
            if output.supportedFlashModes.contains(flash) { settings.flashMode = flash }

            let processor = PhotoCaptureProcessor { processed, rawURL in
                Task { @MainActor in await self?.finishCapture(processed: processed, rawURL: rawURL, aspect: aspect) }
            }
            output.capturePhoto(with: settings, delegate: processor)
        }
    }

    private func finishCapture(processed: Data?, rawURL: URL?, aspect: AspectRatio) async {
        isCapturing = false
        guard let processed else {
            errorMessage = "The photo couldn't be captured. Try again."
            return
        }
        // Keep the shot editable even if saving the original fails.
        lastCapture = CapturedPhoto(processedData: processed, aspect: aspect)
        do {
            try await PhotoSaver.saveOriginal(processed, rawURL: rawURL)
        } catch PhotoSaverError.denied {
            errorMessage = "Mono can't save to Photos. Allow access in Settings › Privacy › Photos."
        } catch {
            errorMessage = "The original couldn't be saved: \(error.localizedDescription)"
        }
        // On success Photos moved the DNG; on failure don't leave a 25–75MB file in tmp.
        if let rawURL { try? FileManager.default.removeItem(at: rawURL) }
    }
}

/// One capture's delegate. Keeps itself alive until the capture finishes.
private final class PhotoCaptureProcessor: NSObject, AVCapturePhotoCaptureDelegate {
    private var processed: Data?
    private var rawURL: URL?
    private var keepAlive: PhotoCaptureProcessor?
    private let completion: (Data?, URL?) -> Void

    init(completion: @escaping (Data?, URL?) -> Void) {
        self.completion = completion
        super.init()
        keepAlive = self
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        guard error == nil, let data = photo.fileDataRepresentation() else { return }
        if photo.isRawPhoto {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension("dng")
            if (try? data.write(to: url)) != nil { rawURL = url }
        } else {
            processed = data
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings, error: Error?) {
        completion(processed, rawURL)
        keepAlive = nil
    }
}
