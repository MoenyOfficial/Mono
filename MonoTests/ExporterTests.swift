import XCTest
import ImageIO
@testable import Mono

final class ExporterTests: XCTestCase {
    private func decode(_ data: Data) throws -> (CGImage, [CFString: Any]) {
        let src = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
        let img = try XCTUnwrap(CGImageSourceCreateImageAtIndex(src, 0, nil))
        let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] ?? [:]
        return (img, props)
    }

    private func edit(_ frame: FrameStyle, crop: CGRect = CGRect(x: 0, y: 0, width: 1, height: 1)) -> EditState {
        var e = EditState()
        e.frame = frame
        e.cropNormalized = crop
        return e
    }

    func testExportRoundTrip() throws {
        let data = makeJPEG(width: 1000, height: 750, properties: [kCGImagePropertyExifDictionary: [kCGImagePropertyExifFNumber: 1.8]])
        let out = try Exporter.render(data, edit: edit(.white), frameNumber: 1)
        let (img, props) = try decode(out.image)
        XCTAssertEqual([img.width, img.height], [1090, 870])
        let exif = try XCTUnwrap(props[kCGImagePropertyExifDictionary] as? [CFString: Any])
        XCTAssertEqual((exif[kCGImagePropertyExifFNumber] as? NSNumber)?.doubleValue ?? 0, 1.8, accuracy: 0.001)
        XCTAssertEqual((props[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1, 1)
    }

    func testExportAppliesCrop() throws {
        let data = makeJPEG(width: 1000, height: 750)
        let out = try Exporter.render(data, edit: edit(.plain, crop: CGRect(x: 0.125, y: 0, width: 0.75, height: 1)), frameNumber: 1)
        let (img, _) = try decode(out.image)
        XCTAssertEqual([img.width, img.height], [750, 750])
    }

    func testExportRotatedSource() throws {
        let data = makeJPEG(width: 400, height: 300, properties: [kCGImagePropertyOrientation: 6])
        let (img, _) = try decode(try Exporter.render(data, edit: edit(.plain), frameNumber: 1).image)
        XCTAssertEqual([img.width, img.height], [300, 400])
    }

    func testExportNoExif() throws {
        var e = edit(.specs)
        e.dateStamp = .ddmmyyyy
        XCTAssertNoThrow(try Exporter.render(makeJPEG(width: 300, height: 200), edit: e, frameNumber: 1))
    }

    func testUnreadableThrows() {
        XCTAssertThrowsError(try Exporter.render(Data([0]), edit: EditState(), frameNumber: 1)) { error in
            XCTAssertEqual(error as? ExportError, .unreadable)
        }
    }
}
