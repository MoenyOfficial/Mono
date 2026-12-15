import SwiftUI

/// Thirds grid, level line and one hint. Never part of the captured photo.
struct GuideOverlayView: View {
    let hint: Hint
    /// Hidden while following a found shot, which has its own instruction.
    var showsLabel = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack {
                Path { p in
                    for f in [1.0 / 3, 2.0 / 3] {
                        p.move(to: CGPoint(x: w * f, y: 0)); p.addLine(to: CGPoint(x: w * f, y: h))
                        p.move(to: CGPoint(x: 0, y: h * f)); p.addLine(to: CGPoint(x: w, y: h * f))
                    }
                }
                .stroke(.white.opacity(0.25), lineWidth: 1)

                if case let .level(degrees) = hint {
                    Rectangle()
                        .fill(abs(degrees) < 2 ? Color.white : Color(red: 1, green: 0.84, blue: 0.04))
                        .frame(width: w * 0.4, height: 2)
                        .rotationEffect(.degrees(-degrees))
                        .position(x: w / 2, y: h / 2)
                }

                if showsLabel {
                    label
                        .font(.footnote.weight(.semibold))
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(.black.opacity(0.55), in: Capsule())
                        .foregroundStyle(.white)
                        .position(x: w / 2, y: 22)
                        .id(hint.kind)
                        .transition(.opacity)
                }
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: hint.kind)
        }
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }

    private var text: String {
        switch hint {
        case .level: return "Level the phone"
        case .subjectAtEdge: return "Subject cut off at edge"
        case .moveToThird: return "Move subject to a third"
        case .looksGood: return "Looks good"
        }
    }

    @ViewBuilder private var label: some View {
        if case let .moveToThird(dx, dy) = hint {
            HStack(spacing: 6) {
                Image(systemName: "arrow.right").rotationEffect(.radians(atan2(dy, dx)))
                Text(text)
            }
        } else {
            Text(text)
        }
    }
}
