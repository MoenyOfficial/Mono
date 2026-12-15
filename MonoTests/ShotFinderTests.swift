import UIKit
import XCTest
@testable import Mono

final class ShotFinderTests: XCTestCase {
    private let view = CGRect(x: 0, y: 0, width: 900, height: 1200)

    func testFindsShotAroundObjectOnAThird() throws {
        let object = CGRect(x: 600, y: 300, width: 120, height: 120)
        let best = try XCTUnwrap(ShotFinder.best(in: view, aspect: .r3x4, objects: [object], faces: []).first)
        XCTAssertTrue(best.contains(object))
        XCTAssertLessThanOrEqual(best.width, view.width * 0.75 + 1)
        XCTAssertEqual(best.width / best.height, 0.75, accuracy: 0.01)
        let c = CGPoint(x: object.midX, y: object.midY)
        let nearest = thirdsPoints(in: best).map { hypot($0.x - c.x, $0.y - c.y) }.min()!
        XCTAssertLessThan(nearest, 0.1 * best.width, "\(best)")
    }

    func testNoObjectsFindsNothing() {
        XCTAssertTrue(ShotFinder.best(in: view, aspect: .r3x4, objects: [], faces: []).isEmpty)
    }

    func testNeverCutsAFace() {
        let face = CGRect(x: 50, y: 500, width: 200, height: 200)
        let shots = ShotFinder.best(in: view, aspect: .r3x4, objects: [CGRect(x: 700, y: 200, width: 100, height: 100)], faces: [face])
        XCTAssertFalse(shots.isEmpty)
        for s in shots { XCTAssertTrue(s.contains(face) || !s.intersects(face), "\(s)") }
    }

    func testResultsAreDistinct() {
        let shots = ShotFinder.best(in: view, aspect: .r3x4, objects: [CGRect(x: 600, y: 300, width: 120, height: 120)], faces: [])
        for (i, a) in shots.enumerated() {
            for b in shots[(i + 1)...] {
                let inter = a.intersection(b)
                let union = a.width * a.height + b.width * b.height - inter.width * inter.height
                XCTAssertLessThan(inter.width * inter.height / union, 0.5)
            }
        }
    }

    func testGuidance() {
        let size = CGSize(width: 900, height: 1200)
        XCTAssertEqual(ShotFinder.guidance(target: CGRect(x: 300, y: 100, width: 300, height: 400), view: size), .move(x: nil, y: .up))
        XCTAssertEqual(ShotFinder.guidance(target: CGRect(x: 0, y: 400, width: 300, height: 400), view: size), .move(x: .left, y: nil))
        XCTAssertEqual(ShotFinder.guidance(target: CGRect(x: 600, y: 400, width: 300, height: 400), view: size), .move(x: .right, y: nil))
        XCTAssertEqual(ShotFinder.guidance(target: CGRect(x: 300, y: 900, width: 300, height: 400), view: size), .move(x: nil, y: .down))
        // Off on both axes: both directions at once, like "right & up".
        XCTAssertEqual(ShotFinder.guidance(target: CGRect(x: 550, y: 100, width: 300, height: 400), view: size), .move(x: .right, y: .up))
        if case let .zoomIn(ratio) = ShotFinder.guidance(target: CGRect(x: 225, y: 300, width: 450, height: 600), view: size) {
            XCTAssertEqual(ratio, 2, accuracy: 0.01)
        } else {
            XCTFail("expected zoomIn")
        }
        XCTAssertEqual(ShotFinder.guidance(target: CGRect(x: 10, y: 10, width: 880, height: 1180), view: size), .ready)
        XCTAssertEqual(ShotFinder.guidance(target: CGRect(x: -100, y: -133, width: 1100, height: 1466), view: size), .zoomOut)
    }

    func testPhaseFollowsGuidance() {
        XCTAssertEqual(CameraManager.phase(for: .move(x: .left, y: nil), autoZoomed: false, zooming: false), .guiding)
        XCTAssertEqual(CameraManager.phase(for: .zoomIn(ratio: 2), autoZoomed: false, zooming: false), .guiding)
        XCTAssertEqual(CameraManager.phase(for: .zoomIn(ratio: 2), autoZoomed: true, zooming: true), .zooming)
        // Zoomed once and still short: the lens is at its limit, so this is as good as it gets.
        XCTAssertEqual(CameraManager.phase(for: .zoomIn(ratio: 1.3), autoZoomed: true, zooming: false), .ready)
        XCTAssertEqual(CameraManager.phase(for: .ready, autoZoomed: false, zooming: false), .ready)
    }

    func testMoveCapsuleWordingAndSymbol() {
        let both = ViewfinderView.moveCapsule(x: .right, y: .up)
        XCTAssertEqual(both.text, "Move right and up")
        XCTAssertEqual(both.symbol, "arrow.up.right")
        let one = ViewfinderView.moveCapsule(x: nil, y: .down)
        XCTAssertEqual(one.text, "Move down")
        XCTAssertEqual(one.symbol, "arrow.down")
        XCTAssertNotNil(UIImage(systemName: both.symbol))
        XCTAssertNotNil(UIImage(systemName: ViewfinderView.moveCapsule(x: .left, y: .down).symbol))
    }

    func testZoomScalesAboutCenter() {
        let r = ShotFinder.scaled(CGRect(x: 400, y: 500, width: 100, height: 200), about: CGPoint(x: 450, y: 600), by: 2)
        XCTAssertEqual(r, CGRect(x: 350, y: 400, width: 200, height: 400))
    }

    func testAlignmentToShiftSign() {
        let v = ShotFinder.shift(fromAlignment: CGAffineTransform(translationX: 20, y: -10))
        XCTAssertEqual(v, CGVector(dx: 20, dy: 10))
    }

    /// Real Vision registration on synthetic images: content moved right 20, down 10 (top-left coords).
    func testRegistrationDetectsShift() throws {
        func scene(offset: CGPoint) -> CGImage {
            let ctx = CGContext(data: nil, width: 400, height: 300, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            ctx.translateBy(x: 0, y: 300); ctx.scaleBy(x: 1, y: -1)  // top-left origin
            ctx.setFillColor(gray: 0.1, alpha: 1); ctx.fill(CGRect(x: 0, y: 0, width: 400, height: 300))
            let shapes = [CGRect(x: 60, y: 50, width: 70, height: 40), CGRect(x: 200, y: 120, width: 50, height: 90),
                          CGRect(x: 300, y: 40, width: 40, height: 40), CGRect(x: 110, y: 190, width: 120, height: 30)]
            for (i, s) in shapes.enumerated() {
                ctx.setFillColor(gray: 0.4 + 0.15 * CGFloat(i), alpha: 1)
                ctx.fill(s.offsetBy(dx: offset.x, dy: offset.y))
            }
            return ctx.makeImage()!
        }
        guard let v = ShotFinder.contentShift(from: scene(offset: .zero), to: scene(offset: CGPoint(x: 20, y: 10))) else {
            throw XCTSkip("Vision registration unavailable in this Simulator")
        }
        XCTAssertEqual(v.dx, 20, accuracy: 3)
        XCTAssertEqual(v.dy, 10, accuracy: 3)
    }
}
