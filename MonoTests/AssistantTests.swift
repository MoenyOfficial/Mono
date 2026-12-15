import XCTest
import Vision
@testable import Mono

final class AssistantTests: XCTestCase {
    private let size = CGSize(width: 4000, height: 3000)

    func testAutoCropKeepsFaceAndUsesThirds() {
        let r = AutoCrop.choose(imageSize: size, aspect: .r1x1, faces: [], subject: CGRect(x: 3000, y: 1200, width: 400, height: 400))
        XCTAssertEqual(r.size, CGSize(width: 3000, height: 3000))
        // Ideal x 1200 (subject centre 3200 on the right third) is clamped to the edge, 1000.
        XCTAssertEqual(r.minX, 1000, accuracy: 15)
    }

    func testAutoCropNeverCutsFace() {
        let face = CGRect(x: 100, y: 1000, width: 600, height: 600)
        let r = AutoCrop.choose(imageSize: size, aspect: .r1x1, faces: [face], subject: CGRect(x: 3200, y: 1000, width: 400, height: 400))
        XCTAssertTrue(r.contains(face), "\(r)")
    }

    func testAutoCropOriginalIsFull() {
        XCTAssertEqual(AutoCrop.choose(imageSize: size, aspect: .original, faces: [], subject: CGRect(x: 0, y: 0, width: 10, height: 10)),
                       CGRect(origin: .zero, size: size))
    }

    func testAutoCropNoSubjectCenters() {
        let r = AutoCrop.choose(imageSize: size, aspect: .r1x1, faces: [], subject: nil)
        XCTAssertEqual(r.minX, Cropper.centerCrop(size, to: .r1x1).minX, accuracy: 15)
    }

    func testSuggestRules() {
        XCTAssertEqual(LookSuggester.suggest(labels: ["food": 0.9], faceCount: 0, meanLuminance: 0.5), LookSuggestion(presetID: "warm", frame: .white))
        XCTAssertEqual(LookSuggester.suggest(labels: [:], faceCount: 2, meanLuminance: 0.5), LookSuggestion(presetID: "p400", frame: .white))
        XCTAssertEqual(LookSuggester.suggest(labels: [:], faceCount: 0, meanLuminance: 0.1), LookSuggestion(presetID: "n1600", frame: .black))
        XCTAssertEqual(LookSuggester.suggest(labels: ["mountain": 0.6], faceCount: 0, meanLuminance: 0.5), LookSuggestion(presetID: "warm", frame: .paper))
        XCTAssertEqual(LookSuggester.suggest(labels: [:], faceCount: 0, meanLuminance: 0.5), LookSuggestion(presetID: "mono", frame: .specs))
        XCTAssertEqual(LookSuggester.suggest(labels: [:], faceCount: 1, meanLuminance: 0.1), LookSuggestion(presetID: "n1600", frame: .black))
    }

    func testLabelIdentifiersExist() throws {
        let known: Set<String>
        do {
            known = Set(try VNClassifyImageRequest().supportedIdentifiers())
        } catch {
            throw XCTSkip("Vision classifier unavailable in simulator")
        }
        for (name, set) in [("landscape", LookSuggester.landscapeLabels), ("food", LookSuggester.foodLabels)] {
            let unknown = set.subtracting(known)
            if !unknown.isEmpty { print("Unknown \(name) labels: \(unknown.sorted())") }
            XCTAssertGreaterThanOrEqual(set.intersection(known).count, 3, name)
        }
    }

    func testTilt() {
        XCTAssertEqual(ShotGuide.tilt(gravityX: 0, gravityY: -1), 0, accuracy: 0.001)
        XCTAssertEqual(ShotGuide.tilt(gravityX: -1, gravityY: 0), 0, accuracy: 0.001)
        let r = 3 * Double.pi / 180
        XCTAssertEqual(ShotGuide.tilt(gravityX: sin(r), gravityY: -cos(r)), 3, accuracy: 0.1)
    }

    func testHintPriority() {
        let frame = CGSize(width: 300, height: 400)
        XCTAssertEqual(ShotGuide.hint(tiltDegrees: 5, subject: nil, frame: frame).kind, 0)
        XCTAssertEqual(ShotGuide.hint(tiltDegrees: 0, subject: CGRect(x: 0, y: 150, width: 60, height: 60), frame: frame), .subjectAtEdge)
        if case let .moveToThird(dx, dy) = ShotGuide.hint(tiltDegrees: 0, subject: CGRect(x: 120, y: 170, width: 60, height: 60), frame: frame) {
            XCTAssertEqual(hypot(dx, dy), 1, accuracy: 0.01)
        } else {
            XCTFail("expected moveToThird")
        }
        XCTAssertEqual(ShotGuide.hint(tiltDegrees: 0, subject: CGRect(x: 70, y: 103.3, width: 60, height: 60), frame: frame), .looksGood)
    }

    func testStabilizer() {
        var s = HintStabilizer()
        XCTAssertEqual(s.feed(.level(degrees: 5)), .looksGood)
        XCTAssertEqual(s.feed(.level(degrees: 5)), .level(degrees: 5))
        XCTAssertEqual(s.feed(.level(degrees: 4)), .level(degrees: 4))
    }
}
