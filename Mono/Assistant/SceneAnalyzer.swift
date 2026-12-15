import AVFoundation
import CoreImage
import CoreMotion
import os
import QuartzCore
import Vision

struct SceneReport {
    var faces: [CGRect] = []
    var subject: CGRect?
    var labels: [String: Float] = [:]
    var meanLuminance = 0.5
}

/// On-device Vision analysis: live hints for the viewfinder, and a one-shot report for the editor.
final class SceneAnalyzer: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    /// Hint plus the subject in normalised preview coordinates (top-left origin).
    var onLive: (@MainActor (Hint, CGRect?) -> Void)?

    private let queue = DispatchQueue(label: "mono.analysis")
    private let motion = CMMotionManager()
    private let state = OSAllocatedUnfairLock(initialState: (tilt: 0.0, aspect: AspectRatio.r3x4))
    private var lastAnalysis: CFTimeInterval = 0
    private var stabilizer = HintStabilizer()

    func setAspect(_ aspect: AspectRatio) {
        state.withLock { $0.aspect = aspect }
    }

    func attach(to output: AVCaptureVideoDataOutput) {
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: queue)
        guard motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive else { return }
        motion.deviceMotionUpdateInterval = 0.1
        motion.startDeviceMotionUpdates(to: .main) { [state] m, _ in
            guard let g = m?.gravity else { return }
            let t = ShotGuide.tilt(gravityX: g.x, gravityY: g.y)
            state.withLock { $0.tilt = t }
        }
    }

    func detach(from output: AVCaptureVideoDataOutput) {
        output.setSampleBufferDelegate(nil, queue: nil)
        motion.stopDeviceMotionUpdates()
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        let now = CACurrentMediaTime()
        let hot = ProcessInfo.processInfo.thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue
        guard now - lastAnalysis >= (hot ? 0.5 : 0.25), let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        lastAnalysis = now

        let faces = VNDetectFaceRectanglesRequest()
        let saliency = VNGenerateAttentionBasedSaliencyImageRequest()
        try? VNImageRequestHandler(cvPixelBuffer: buffer, orientation: .up).perform([faces, saliency])

        let (tilt, aspect) = state.withLock { ($0.tilt, $0.aspect) }
        let bufferSize = CGSize(width: CVPixelBufferGetWidth(buffer), height: CVPixelBufferGetHeight(buffer))
        // The preview shows the centre crop of the buffer for the chosen aspect.
        let visible = Cropper.centerCrop(bufferSize, to: aspect)

        let faceRects = (faces.results ?? []).map { Self.pixels($0.boundingBox, in: bufferSize) }
        let salient = (saliency.results?.first?.salientObjects ?? [])
            .max { $0.boundingBox.width * $0.boundingBox.height < $1.boundingBox.width * $1.boundingBox.height }
            .map { Self.pixels($0.boundingBox, in: bufferSize) }
        let subject = (salient ?? faceRects.first.map { faceRects.dropFirst().reduce($0) { $0.union($1) } })?
            .offsetBy(dx: -visible.minX, dy: -visible.minY)
            .intersection(CGRect(origin: .zero, size: visible.size))
        let usable = subject.flatMap { $0.isNull || $0.isEmpty ? nil : $0 }

        let shown = stabilizer.feed(ShotGuide.hint(tiltDegrees: tilt, subject: usable, frame: visible.size))
        let normalised = usable.map {
            CGRect(x: $0.minX / visible.width, y: $0.minY / visible.height, width: $0.width / visible.width, height: $0.height / visible.height)
        }
        let callback = onLive
        DispatchQueue.main.async {
            MainActor.assumeIsolated { callback?(shown, normalised) }
        }
    }

    /// Vision's normalised, bottom-left rect → pixels, top-left origin.
    private static func pixels(_ r: CGRect, in size: CGSize) -> CGRect {
        CGRect(x: r.minX * size.width, y: (1 - r.maxY) * size.height, width: r.width * size.width, height: r.height * size.height)
    }

    static func analyze(_ image: CGImage) async -> SceneReport {
        await Task.detached(priority: .userInitiated) {
            let size = CGSize(width: image.width, height: image.height)
            let handler = VNImageRequestHandler(cgImage: image, orientation: .up)
            var report = SceneReport()

            // Separate performs, so one unavailable request (e.g. in the Simulator) doesn't drop the others.
            let faces = VNDetectFaceRectanglesRequest()
            if (try? handler.perform([faces])) != nil {
                report.faces = (faces.results ?? []).map { pixels($0.boundingBox, in: size) }
            }
            let saliency = VNGenerateAttentionBasedSaliencyImageRequest()
            if (try? handler.perform([saliency])) != nil {
                report.subject = (saliency.results?.first?.salientObjects ?? [])
                    .max { $0.boundingBox.width * $0.boundingBox.height < $1.boundingBox.width * $1.boundingBox.height }
                    .map { pixels($0.boundingBox, in: size) }
            }
            let classify = VNClassifyImageRequest()
            if (try? handler.perform([classify])) != nil {
                for o in classify.results ?? [] where o.confidence >= 0.1 { report.labels[o.identifier] = o.confidence }
            }
            report.meanLuminance = meanLuminance(image) ?? 0.5
            return report
        }.value
    }

    private static func meanLuminance(_ image: CGImage) -> Double? {
        let ci = CIImage(cgImage: image)
        let f = CIFilter(name: "CIAreaAverage", parameters: [kCIInputImageKey: ci, kCIInputExtentKey: CIVector(cgRect: ci.extent)])
        guard let out = f?.outputImage else { return nil }
        var px = [UInt8](repeating: 0, count: 4)
        FilmProcessor.shared.context.render(out, toBitmap: &px, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
                                            format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
        return (0.2126 * Double(px[0]) + 0.7152 * Double(px[1]) + 0.0722 * Double(px[2])) / 255
    }
}
