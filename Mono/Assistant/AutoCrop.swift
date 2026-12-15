import CoreGraphics

/// The four rule-of-thirds intersections of `rect`.
func thirdsPoints(in rect: CGRect) -> [CGPoint] {
    let xs: [CGFloat] = [rect.minX + rect.width / 3, rect.minX + rect.width * 2 / 3]
    let ys: [CGFloat] = [rect.minY + rect.height / 3, rect.minY + rect.height * 2 / 3]
    var points: [CGPoint] = []
    for x in xs {
        for y in ys { points.append(CGPoint(x: x, y: y)) }
    }
    return points
}

enum AutoCrop {
    /// Best crop of `aspect`: keeps every face whole, puts the subject nearest a thirds point.
    /// All rects in pixels, top-left origin.
    static func choose(imageSize: CGSize, aspect: AspectRatio, faces: [CGRect], subject: CGRect?) -> CGRect {
        let center = Cropper.centerCrop(imageSize, to: aspect)
        let free = CGSize(width: imageSize.width - center.width, height: imageSize.height - center.height)
        guard free.width > 0.5 || free.height > 0.5 else { return center }
        let horizontal = free.width > 0.5

        let target: CGPoint
        if let subject {
            target = CGPoint(x: subject.midX, y: subject.midY)
        } else if let first = faces.first {
            let u = faces.dropFirst().reduce(first) { $0.union($1) }
            target = CGPoint(x: u.midX, y: u.midY)
        } else {
            return center
        }

        let candidates = (0...100).map { i -> CGRect in
            let t = CGFloat(i) / 100
            return CGRect(x: horizontal ? (free.width * t).rounded() : 0,
                          y: horizontal ? 0 : (free.height * t).rounded(),
                          width: center.width, height: center.height)
        }
        let keepsFaces = candidates.filter { c in faces.allSatisfy { c.contains($0) } }
        let pool = keepsFaces.isEmpty ? candidates : keepsFaces

        func score(_ c: CGRect) -> CGFloat {
            var best = CGFloat.greatestFiniteMagnitude
            for p in thirdsPoints(in: c) {
                best = min(best, hypot(p.x - target.x, p.y - target.y))
            }
            return best
        }
        func distanceFromCenter(_ c: CGRect) -> CGFloat { abs(c.minX - center.minX) + abs(c.minY - center.minY) }

        return pool.min { a, b in
            let sa = score(a), sb = score(b)
            return abs(sa - sb) < 0.5 ? distanceFromCenter(a) < distanceFromCenter(b) : sa < sb
        }!
    }
}
