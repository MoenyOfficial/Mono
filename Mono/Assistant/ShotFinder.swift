import CoreGraphics
import CoreImage
import Vision

/// What the photographer should do next to line up with the found shot.
enum ShotGuidance: Equatable {
    enum Direction { case up, down, left, right }
    /// One or both axes; never both nil.
    case move(x: Direction?, y: Direction?)
    case zoomIn(ratio: CGFloat)
    case zoomOut
    case ready
}

/// Finds the best composition inside the current view. All rects in pixels, top-left origin.
enum ShotFinder {
    static let scales: [CGFloat] = [0.35, 0.45, 0.55, 0.65, 0.75]
    static let idealFill: CGFloat = 0.2

    /// 5 scales × 11×11 positions of the view's aspect, inside `view`.
    static func candidates(in view: CGRect, aspect: AspectRatio) -> [CGRect] {
        let full = Cropper.centerCrop(view.size, to: aspect)
        var result: [CGRect] = []
        for s in scales {
            let w = full.width * s, h = full.height * s
            for ix in 0...10 {
                for iy in 0...10 {
                    let x = view.minX + (view.width - w) * CGFloat(ix) / 10
                    let y = view.minY + (view.height - h) * CGFloat(iy) / 10
                    result.append(CGRect(x: x, y: y, width: w, height: h))
                }
            }
        }
        return result
    }

    /// Higher is better; nil when the frame breaks a hard rule (cuts a face, holds no whole subject).
    static func score(_ r: CGRect, objects: [CGRect], faces: [CGRect]) -> CGFloat? {
        for f in faces where r.intersects(f) && !r.contains(f) { return nil }
        let margin = 0.04 * min(r.width, r.height)
        let safe = r.insetBy(dx: margin, dy: margin)
        let inside = (objects + faces).filter { safe.contains($0) }
        guard let subject = inside.max(by: { area($0) < area($1) }) else { return nil }

        let fill = area(subject) / area(r)
        guard fill >= 0.03, fill <= 0.6 else { return nil }

        let c = CGPoint(x: subject.midX, y: subject.midY)
        var thirds = CGFloat.greatestFiniteMagnitude
        for p in thirdsPoints(in: r) { thirds = min(thirds, hypot(p.x - c.x, p.y - c.y)) }
        thirds /= min(r.width, r.height)

        let fillPenalty = abs(log(fill / idealFill)) * 0.15
        var cut: CGFloat = 0
        for o in objects where r.intersects(o) && !r.contains(o) {
            cut += area(r.intersection(o)) / max(area(o), 1)
        }
        return -thirds - fillPenalty - 0.5 * cut
    }

    /// Up to `limit` best frames, best first, overlapping each other by less than half.
    static func best(in view: CGRect, aspect: AspectRatio, objects: [CGRect], faces: [CGRect], limit: Int = 5) -> [CGRect] {
        let scored = candidates(in: view, aspect: aspect)
            .compactMap { r in score(r, objects: objects, faces: faces).map { (r, $0) } }
            .sorted { $0.1 > $1.1 }
        var picked: [CGRect] = []
        for (r, _) in scored where picked.count < limit {
            if picked.allSatisfy({ iou($0, r) < 0.5 }) { picked.append(r) }
        }
        return picked
    }

    /// Next instruction for `target` inside a view of `view` size (same coordinate space).
    static func guidance(target: CGRect, view: CGSize) -> ShotGuidance {
        let short = min(view.width, view.height)
        let dx = target.midX - view.width / 2, dy = target.midY - view.height / 2
        let limit = 0.06 * short
        let x: ShotGuidance.Direction? = abs(dx) > limit ? (dx < 0 ? .left : .right) : nil
        let y: ShotGuidance.Direction? = abs(dy) > limit ? (dy < 0 ? .up : .down) : nil
        if x != nil || y != nil { return .move(x: x, y: y) }
        let ratio = view.width / target.width
        if ratio > 1.12 { return .zoomIn(ratio: ratio) }
        if ratio < 0.9 { return .zoomOut }
        return .ready
    }

    static func scaled(_ r: CGRect, about c: CGPoint, by z: CGFloat) -> CGRect {
        CGRect(x: c.x + (r.minX - c.x) * z, y: c.y + (r.minY - c.y) * z, width: r.width * z, height: r.height * z)
    }

    /// How far scene content moved from `previous` to `current`, in pixels, top-left origin. Nil if Vision fails.
    static func contentShift(from previous: CGImage, to current: CGImage) -> CGVector? {
        let request = VNTranslationalImageRegistrationRequest(targetedCGImage: previous)
        guard (try? VNImageRequestHandler(cgImage: current).perform([request])) != nil,
              let t = (request.results?.first as? VNImageTranslationAlignmentObservation)?.alignmentTransform
        else { return nil }
        return shift(fromAlignment: t)
    }

    /// Vision's alignment transform (bottom-left origin) → content shift in top-left coordinates.
    static func shift(fromAlignment t: CGAffineTransform) -> CGVector {
        CGVector(dx: t.tx, dy: -t.ty)
    }

    /// iOS 18+: Apple's on-device "how good is this photo" score, -1…1.
    static func aestheticScore(_ image: CGImage) -> Float? {
        guard #available(iOS 18.0, *) else { return nil }
        let request = VNCalculateImageAestheticsScoresRequest()
        guard (try? VNImageRequestHandler(cgImage: image).perform([request])) != nil,
              let o = request.results?.first, !o.isUtility else { return nil }
        return o.overallScore
    }

    private static func area(_ r: CGRect) -> CGFloat { r.isNull ? 0 : r.width * r.height }

    private static func iou(_ a: CGRect, _ b: CGRect) -> CGFloat {
        let i = area(a.intersection(b))
        return i / max(area(a) + area(b) - i, 1)
    }
}
