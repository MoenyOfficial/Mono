import CoreGraphics
import Foundation

enum Hint: Equatable {
    case level(degrees: Double)
    case subjectAtEdge
    case moveToThird(dx: Double, dy: Double)
    case looksGood

    /// Case identity, ignoring payloads.
    var kind: Int {
        switch self {
        case .level: return 0
        case .subjectAtEdge: return 1
        case .moveToThird: return 2
        case .looksGood: return 3
        }
    }
}

enum ShotGuide {
    /// Roll from gravity, folded so portrait and landscape holds both read near 0.
    static func tilt(gravityX: Double, gravityY: Double) -> Double {
        let angle = atan2(gravityX, -gravityY) * 180 / .pi
        return angle - (angle / 90).rounded() * 90
    }

    /// `subject` and `frame` share one coordinate space (top-left origin).
    static func hint(tiltDegrees: Double, subject: CGRect?, frame: CGSize) -> Hint {
        if abs(tiltDegrees) > 2 { return .level(degrees: tiltDegrees) }
        guard let s = subject else { return .looksGood }
        let short = min(frame.width, frame.height)
        let margin = 0.03 * short
        if s.minX <= margin || s.minY <= margin || s.maxX >= frame.width - margin || s.maxY >= frame.height - margin {
            return .subjectAtEdge
        }
        let c = CGPoint(x: s.midX, y: s.midY)
        var nearest = CGPoint.zero
        var nearestDistance = CGFloat.greatestFiniteMagnitude
        for p in thirdsPoints(in: CGRect(origin: .zero, size: frame)) {
            let d = hypot(p.x - c.x, p.y - c.y)
            if d < nearestDistance { nearestDistance = d; nearest = p }
        }
        let dx = nearest.x - c.x, dy = nearest.y - c.y
        let distance = hypot(dx, dy)
        if distance > 0.10 * short { return .moveToThird(dx: dx / distance, dy: dy / distance) }
        return .looksGood
    }
}

/// Stops hints flickering: a new kind shows only after it arrives twice in a row.
struct HintStabilizer {
    private(set) var shown: Hint = .looksGood
    private var pending: Hint?

    mutating func feed(_ h: Hint) -> Hint {
        if h.kind == shown.kind {
            shown = h
            pending = nil
        } else if let p = pending, p.kind == h.kind {
            shown = h
            pending = nil
        } else {
            pending = h
        }
        return shown
    }
}
