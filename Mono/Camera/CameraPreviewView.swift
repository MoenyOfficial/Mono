import AVFoundation
import SwiftUI

/// Live camera feed. Reports taps (view point + device point), pinch scale deltas and vertical drags.
struct CameraPreviewView: UIViewRepresentable {
    let camera: CameraManager
    var onTap: (CGPoint, CGPoint) -> Void
    var onPinch: (CGFloat) -> Void
    var onVerticalDrag: (CGFloat) -> Void

    final class PreviewUIView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> PreviewUIView {
        let view = PreviewUIView()
        view.backgroundColor = .black
        view.previewLayer.session = camera.session
        view.previewLayer.videoGravity = .resizeAspectFill
        let c = context.coordinator
        view.addGestureRecognizer(UITapGestureRecognizer(target: c, action: #selector(Coordinator.tap(_:))))
        view.addGestureRecognizer(UIPinchGestureRecognizer(target: c, action: #selector(Coordinator.pinch(_:))))
        let pan = UIPanGestureRecognizer(target: c, action: #selector(Coordinator.pan(_:)))
        pan.maximumNumberOfTouches = 1
        view.addGestureRecognizer(pan)
        camera.attachPreview(view.previewLayer)
        return view
    }

    func updateUIView(_ uiView: PreviewUIView, context: Context) {
        context.coordinator.parent = self
    }

    @MainActor final class Coordinator: NSObject {
        var parent: CameraPreviewView
        init(_ parent: CameraPreviewView) { self.parent = parent }

        @objc func tap(_ g: UITapGestureRecognizer) {
            guard let view = g.view as? PreviewUIView else { return }
            let point = g.location(in: view)
            parent.onTap(point, view.previewLayer.captureDevicePointConverted(fromLayerPoint: point))
        }

        @objc func pinch(_ g: UIPinchGestureRecognizer) {
            parent.onPinch(g.scale)
            g.scale = 1
        }

        @objc func pan(_ g: UIPanGestureRecognizer) {
            parent.onVerticalDrag(g.translation(in: g.view).y)
            g.setTranslation(.zero, in: g.view)
        }
    }
}
