import SwiftUI

/// The found shot: the rest of the view dims, a thin white frame marks the shot, and a dashed
/// tracer runs from the centre to it. Never part of the photo.
struct ShotTargetOverlay: View {
    /// Normalised preview coordinates, top-left origin.
    let target: CGRect
    let phase: CameraManager.ShotPhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let orange = Color(red: 1, green: 159 / 255, blue: 10 / 255)

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let frame = CGRect(x: target.minX * w, y: target.minY * h, width: target.width * w, height: target.height * h)
            let center = CGPoint(x: w / 2, y: h / 2)
            let ready = phase == .ready
            let showsTracer = phase == .guiding && hypot(frame.midX - center.x, frame.midY - center.y) > 4

            ZStack {
                // Dim everything outside the frame.
                Path { p in
                    p.addRect(CGRect(origin: .zero, size: geo.size))
                    p.addRoundedRect(in: frame, cornerSize: CGSize(width: 10, height: 10))
                }
                .fill(.black.opacity(ready ? 0 : 0.38), style: FillStyle(eoFill: true))

                if showsTracer {
                    TimelineView(.animation(paused: reduceMotion)) { context in
                        let t = context.date.timeIntervalSinceReferenceDate
                        Path { p in
                            p.move(to: center)
                            p.addLine(to: CGPoint(x: frame.midX, y: frame.midY))
                        }
                        // Dashes drift towards the frame, showing which way to go.
                        .stroke(.white.opacity(0.9), style: StrokeStyle(
                            lineWidth: 1.5, lineCap: .round, dash: [4, 5],
                            dashPhase: reduceMotion ? 0 : -CGFloat((t * 22).truncatingRemainder(dividingBy: 9))))
                    }
                }

                if !ready {
                    Path { p in
                        p.move(to: CGPoint(x: frame.midX - 6, y: frame.midY)); p.addLine(to: CGPoint(x: frame.midX + 6, y: frame.midY))
                        p.move(to: CGPoint(x: frame.midX, y: frame.midY - 6)); p.addLine(to: CGPoint(x: frame.midX, y: frame.midY + 6))
                    }
                    .stroke(.white, lineWidth: 1.5)
                }

                RoundedRectangle(cornerRadius: 10)
                    .stroke(ready ? Self.orange : .white, lineWidth: ready ? 2.5 : 1.5)
                    .frame(width: frame.width, height: frame.height)
                    .position(x: frame.midX, y: frame.midY)
                    .opacity(phase == .zooming ? 0.6 : 1)
            }
            .animation(.easeOut(duration: 0.25), value: target)
            .animation(.easeInOut(duration: 0.3), value: phase)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
