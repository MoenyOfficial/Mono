import CoreGraphics
import Foundation
import Observation

enum CropMode { case auto, center }

enum EditorMessage: Equatable {
    case saved, denied
    case failed(String)
}

@Observable @MainActor
final class EditorModel {
    let source: EditSource
    var edit: EditState {
        didSet { if edit != oldValue { schedulePreview() } }
    }
    var cropMode: CropMode = .auto
    var suggestion: LookSuggestion?
    var preview: CGImage?
    var isSaving = false
    var message: EditorMessage?

    @ObservationIgnored private let analyze: (CGImage) async -> SceneReport
    @ObservationIgnored private var thumbnail: CGImage?
    @ObservationIgnored private var metadata = PhotoMetadata()
    @ObservationIgnored private var autoCropRect = CGRect(x: 0, y: 0, width: 1, height: 1)
    @ObservationIgnored private var centerCropRect = CGRect(x: 0, y: 0, width: 1, height: 1)
    @ObservationIgnored private var rendering = false
    @ObservationIgnored private var renderAgain = false
    /// The photo couldn't be decoded; the view shows a message instead of a spinner.
    var unreadable = false

    init(source: EditSource, analyze: @escaping (CGImage) async -> SceneReport = SceneAnalyzer.analyze) {
        self.source = source
        self.analyze = analyze
        let defaults = UserDefaults.standard
        var e = EditState()
        e.aspect = source.aspect
        e.presetID = defaults.string(forKey: AppSettings.lastPresetID) ?? "mono"
        e.frame = FrameStyle(rawValue: defaults.string(forKey: AppSettings.lastFrame) ?? "") ?? .white
        e.dateStamp = DateStampFormat(rawValue: defaults.string(forKey: AppSettings.dateStampFormat) ?? "")
        edit = e
    }

    private var frameNumber: Int { max(1, UserDefaults.standard.integer(forKey: AppSettings.negativeFrameCounter)) }

    static func normalized(_ rect: CGRect, in size: CGSize) -> CGRect {
        guard size.width > 0, size.height > 0 else { return CGRect(x: 0, y: 0, width: 1, height: 1) }
        return CGRect(x: rect.minX / size.width, y: rect.minY / size.height,
                      width: rect.width / size.width, height: rect.height / size.height)
    }

    func prepare() async {
        let data = source.data
        guard let thumb = await Task.detached(priority: .userInitiated, operation: { ImageLoader.thumbnail(data, maxPixel: 2048) }).value else {
            unreadable = true
            message = .failed("Couldn't open that photo.")
            return
        }
        metadata = ExifExtractor.metadata(from: data)

        let report = await analyze(thumb)
        let s = LookSuggester.suggest(labels: report.labels, faceCount: report.faces.count, meanLuminance: report.meanLuminance)
        suggestion = s

        let size = CGSize(width: thumb.width, height: thumb.height)
        autoCropRect = Self.normalized(AutoCrop.choose(imageSize: size, aspect: source.aspect, faces: report.faces, subject: report.subject), in: size)
        centerCropRect = Self.normalized(Cropper.centerCrop(size, to: source.aspect), in: size)

        var e = edit
        e.presetID = s.presetID
        e.frame = s.frame
        e.cropNormalized = autoCropRect
        cropMode = .auto
        edit = e
        thumbnail = thumb  // set after `edit`, so the didSet doesn't schedule a second first render
        await renderPreview()
    }

    func setCropMode(_ mode: CropMode) {
        cropMode = mode
        edit.cropNormalized = mode == .auto ? autoCropRect : centerCropRect
    }

    /// At most one render runs; edits made meanwhile trigger exactly one more render with the newest state.
    private func schedulePreview() {
        guard thumbnail != nil else { return }
        if rendering {
            renderAgain = true
            return
        }
        rendering = true
        Task {
            repeat {
                renderAgain = false
                await renderPreview()
            } while renderAgain
            rendering = false
        }
    }

    /// Renders the downscaled preview through the same pipeline as the export.
    func renderPreview() async {
        guard let thumb = thumbnail else { return }
        let edit = self.edit, meta = metadata, n = frameNumber
        preview = await Task.detached(priority: .userInitiated) {
            Exporter.compose(thumb, edit: edit, metadata: meta, frameNumber: n)
        }.value
    }

    func save() async {
        guard !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        let data = source.data, edit = self.edit, n = frameNumber
        let defaults = UserDefaults.standard
        defaults.set(edit.presetID, forKey: AppSettings.lastPresetID)
        defaults.set(edit.frame.rawValue, forKey: AppSettings.lastFrame)
        defaults.set(edit.dateStamp?.rawValue, forKey: AppSettings.dateStampFormat)
        do {
            let out = try await Task.detached(priority: .userInitiated) {
                try Exporter.render(data, edit: edit, frameNumber: n)
            }.value
            try await PhotoSaver.saveNew(out.image, uti: out.uti)
            if edit.frame == .negative { defaults.set(n + 1, forKey: AppSettings.negativeFrameCounter) }
            message = .saved
        } catch PhotoSaverError.denied {
            message = .denied
        } catch {
            message = .failed("Couldn't save the photo. \(error.localizedDescription)")
        }
    }
}
