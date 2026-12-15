import XCTest
import ImageIO
@testable import Mono

final class ExifTests: XCTestCase {
    private func jpeg(model: String? = nil, exif: [CFString: Any] = [:], orientation: Int? = nil,
                      width: Int = 64, height: Int = 48) -> Data {
        var props: [CFString: Any] = [:]
        if let model { props[kCGImagePropertyTIFFDictionary] = [kCGImagePropertyTIFFModel: model] }
        if !exif.isEmpty { props[kCGImagePropertyExifDictionary] = exif }
        if let orientation { props[kCGImagePropertyOrientation] = orientation }
        return makeJPEG(width: width, height: height, properties: props)
    }

    func testReadsFullExif() throws {
        let data = jpeg(model: "iPhone 15 Pro", exif: [
            kCGImagePropertyExifFNumber: 1.8,
            kCGImagePropertyExifExposureTime: 0.008,
            kCGImagePropertyExifISOSpeedRatings: [80],
            kCGImagePropertyExifFocalLenIn35mmFilm: 24,
            kCGImagePropertyExifDateTimeOriginal: "2024:03:07 14:22:01",
        ])
        let m = ExifExtractor.metadata(from: data)
        XCTAssertEqual(ExifExtractor.specsLine(m, lookName: "Mono"), "iPhone 15 Pro · 24mm · f/1.8 · 1/125s · ISO 80 · Mono")
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: try XCTUnwrap(m.captureDate))
        XCTAssertEqual([parts.year, parts.month, parts.day], [2024, 3, 7])
    }

    func testMissingFieldsAreOmitted() {
        let onlyModel = ExifExtractor.metadata(from: jpeg(model: "iPhone 15 Pro"))
        XCTAssertEqual(ExifExtractor.specsLine(onlyModel, lookName: "Mono"), "iPhone 15 Pro · Mono")
        let none = ExifExtractor.metadata(from: jpeg())
        XCTAssertEqual(ExifExtractor.specsLine(none, lookName: "Mono"), "Mono")
        XCTAssertNil(none.captureDate)
    }

    func testGarbageDataGivesEmptyMetadata() {
        let m = ExifExtractor.metadata(from: Data([1, 2, 3]))
        XCTAssertNil(m.model); XCTAssertNil(m.aperture); XCTAssertNil(m.exposureTime)
        XCTAssertNil(m.iso); XCTAssertNil(m.focalLength35mm); XCTAssertNil(m.captureDate)
    }

    func testShutterStrings() {
        XCTAssertEqual(ExifExtractor.shutterString(0.008), "1/125s")
        XCTAssertEqual(ExifExtractor.shutterString(0.5), "1/2s")
        XCTAssertEqual(ExifExtractor.shutterString(1), "1s")
        XCTAssertEqual(ExifExtractor.shutterString(2.5), "2.5s")
        XCTAssertEqual(ExifExtractor.shutterString(1.0 / 3), "1/3s")
    }

    func testApertureFormatting() {
        let f2 = ExifExtractor.metadata(from: jpeg(exif: [kCGImagePropertyExifFNumber: 2.0]))
        XCTAssertEqual(ExifExtractor.specsLine(f2, lookName: "X"), "f/2 · X")
        let f178 = ExifExtractor.metadata(from: jpeg(exif: [kCGImagePropertyExifFNumber: 1.78]))
        XCTAssertEqual(ExifExtractor.specsLine(f178, lookName: "X"), "f/1.8 · X")
    }

    func testUprightAppliesOrientation() throws {
        let data = jpeg(orientation: 6, width: 400, height: 300)
        let up = try XCTUnwrap(ImageLoader.upright(data))
        XCTAssertEqual([up.width, up.height], [300, 400])
        let thumb = try XCTUnwrap(ImageLoader.thumbnail(data, maxPixel: 200))
        XCTAssertEqual([thumb.width, thumb.height], [150, 200])
    }
}
