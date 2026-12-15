import XCTest
import ImageIO
@testable import Mono

@MainActor
final class EditorModelTests: XCTestCase {
    private func model(width: Int, height: Int, aspect: AspectRatio, orientation: Int? = nil, report: SceneReport) -> EditorModel {
        var props: [CFString: Any] = [:]
        if let orientation { props[kCGImagePropertyOrientation] = orientation }
        let source = EditSource(data: makeJPEG(width: width, height: height, properties: props), aspect: aspect)
        return EditorModel(source: source, analyze: { _ in report })
    }

    func testPrepareAppliesSuggestion() async {
        let m = model(width: 400, height: 300, aspect: .original,
                      report: SceneReport(faces: [CGRect(x: 10, y: 10, width: 50, height: 50)], meanLuminance: 0.5))
        await m.prepare()
        XCTAssertEqual(m.edit.presetID, "p400")
        XCTAssertEqual(m.edit.frame, .white)
        XCTAssertNotNil(m.suggestion)
    }

    func testPrepareAutoCropsCapture() async {
        // Thumbnail of 4000×3000 at 2048px is 2048×1536 (scale 0.512).
        let s: CGFloat = 0.512
        let m = model(width: 4000, height: 3000, aspect: .r1x1,
                      report: SceneReport(subject: CGRect(x: 3000 * s, y: 1200 * s, width: 400 * s, height: 400 * s)))
        await m.prepare()
        XCTAssertEqual(m.edit.cropNormalized.origin.x, 0.25, accuracy: 0.01)
        XCTAssertEqual(m.edit.cropNormalized.width, 0.75, accuracy: 0.01)
    }

    func testCenterModeRestoresCenterCrop() async {
        let m = model(width: 4000, height: 3000, aspect: .r1x1, report: SceneReport(subject: CGRect(x: 1536, y: 600, width: 200, height: 200)))
        await m.prepare()
        m.setCropMode(.center)
        XCTAssertEqual(m.edit.cropNormalized.origin.x, 0.125, accuracy: 0.01)
    }

    func testImportKeepsFullFrame() async {
        let m = model(width: 400, height: 300, aspect: .original, report: SceneReport(subject: CGRect(x: 300, y: 10, width: 50, height: 50)))
        await m.prepare()
        XCTAssertEqual(m.edit.cropNormalized, CGRect(x: 0, y: 0, width: 1, height: 1))
    }

    func testPreviewRendered() async {
        let m = model(width: 400, height: 300, aspect: .original, report: SceneReport())
        await m.prepare()
        XCTAssertNotNil(m.preview)
    }

    func testRapidEditsEndOnLatestEdit() async throws {
        let m = model(width: 400, height: 300, aspect: .original, report: SceneReport())
        await m.prepare()
        for style in [FrameStyle.plain, .white, .negative, .specs, .plain, .black] { m.edit.frame = style }
        let expected = FrameRenderer.insets(for: .black, imageSize: CGSize(width: 400, height: 300))
        let size = { (m.preview?.width ?? 0, m.preview?.height ?? 0) }
        for _ in 0..<100 where size() != (400 + expected.left + expected.right, 300 + expected.top + expected.bottom) {
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTAssertTrue(size() == (400 + expected.left + expected.right, 300 + expected.top + expected.bottom), "\(size())")
    }

    func testRotatedImportPreviewUpright() async throws {
        let m = model(width: 400, height: 300, aspect: .original, orientation: 6, report: SceneReport())
        await m.prepare()
        m.edit.frame = .plain
        await m.renderPreview()
        let p = try XCTUnwrap(m.preview)
        XCTAssertGreaterThan(p.height, p.width)
    }
}
