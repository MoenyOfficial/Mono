import SwiftUI

/// The found shot: an orange frame, with a dashed line from a centre crosshair to it. Never in the photo.
struct ShotTargetOverlay: View {
    /// Normalised preview coordinates, top-left origin.
    let target: CGRect
    let ready: Bool

    static let orange = Color(red: 1, green: 138 / 255, blue: 30 / 255)

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let frame = CGRect(x: target.minX * w, y: target.minY * h, width: target.width * w, height: target.height * h)
            let center = CGPoint(x: w / 2, y: h / 2)
            ZStack {
                if !ready {
                    Path { p in
                        p.move(to: center)
                        p.addLine(to: CGPoint(x: frame.midX, y: frame.midY))
                    }
                    .stroke(Self.orange, style: StrokeStyle(lineWidth: 1.5, dash: [5, 5]))
                    Path { p in
                        p.move(to: CGPoint(x: center.x - 9, y: center.y)); p.addLine(to: CGPoint(x: center.x + 9, y: center.y))
                        p.move(to: CGPoint(x: center.x, y: center.y - 9)); p.addLine(to: CGPoint(x: center.x, y: center.y + 9))
                    }
                    .stroke(Self.orange, lineWidth: 1.5)
                }
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Self.orange, lineWidth: ready ? 4 : 2.5)
                    .shadow(color: Self.orange.opacity(0.6), radius: 4)
                    .frame(width: frame.width, height: frame.height)
                    .position(x: frame.midX, y: frame.midY)
            }
            .animation(.easeOut(duration: 0.2), value: target)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
