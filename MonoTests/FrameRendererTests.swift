import XCTest
@testable import Mono

final class FrameRendererTests: XCTestCase {
    private let src = makeImage(width: 1000, height: 750, r: 40, g: 90, b: 160)
    private let date: Date = {
        var c = DateComponents(); c.year = 2024; c.month = 3; c.day = 7; c.hour = 12
        return Calendar.current.date(from: c)!
    }()

    private func render(_ img: CGImage, _ style: FrameStyle, stamp: DateStampFormat? = nil) -> CGImage {
        FrameRenderer.render(photo: img, style: style, dateStamp: stamp, date: date, specsText: "iPhone · 24mm · Mono", frameNumber: 7)
    }

    func testInsetsLandscape() {
        let size = CGSize(width: 1000, height: 750)
        XCTAssertEqual(FrameRenderer.insets(for: .white, imageSize: size), FrameInsets(top: 45, left: 45, bottom: 75, right: 45))
        XCTAssertEqual(FrameRenderer.insets(for: .black, imageSize: size), FrameInsets(top: 45, left: 45, bottom: 45, right: 45))
        XCTAssertEqual(FrameRenderer.insets(for: .negative, imageSize: size), FrameInsets(top: 83, left: 30, bottom: 83, right: 30))
        XCTAssertEqual(FrameRenderer.insets(for: .specs, imageSize: size), FrameInsets(top: 38, left: 38, bottom: 120, right: 38))
        XCTAssertEqual(FrameRenderer.insets(for: .plain, imageSize: size), FrameInsets(top: 0, left: 0, bottom: 0, right: 0))
    }

    func testRenderedSizes() {
        for style in FrameStyle.allCases {
            let i = FrameRenderer.insets(for: style, imageSize: CGSize(width: 1000, height: 750))
            let out = render(src, style)
            XCTAssertEqual([out.width, out.height], [1000 + i.left + i.right, 750 + i.top + i.bottom], style.rawValue)
        }
        let white = render(src, .white), negative = render(src, .negative)
        XCTAssertEqual([white.width, white.height], [1090, 870])
        XCTAssertEqual([negative.width, negative.height], [1060, 916])
    }

    func testBorderAndPhotoPixels() {
        let white = render(src, .white)
        let corner = pixel(white, x: 5, y: 5)
        XCTAssertEqual([corner.r, corner.g, corner.b], [255, 255, 255])
        let center = pixel(white, x: 545, y: 45 + 375)
        XCTAssertEqual(Double(center.r), 40, accuracy: 2)
        XCTAssertEqual(Double(center.g), 90, accuracy: 2)
        XCTAssertEqual(Double(center.b), 160, accuracy: 2)
        let black = pixel(render(src, .black), x: 5, y: 5)
        XCTAssertLessThanOrEqual(max(black.r, black.g, black.b), 12)
    }

    func testNegativePortraitStripsOnSides() {
        let i = FrameRenderer.insets(for: .negative, imageSize: CGSize(width: 750, height: 1000))
        XCTAssertEqual(i.left, 83)
        XCTAssertEqual(i.top, 30)
        let out = render(makeImage(width: 750, height: 1000, r: 0, g: 0, b: 0), .negative)
        XCTAssertEqual([out.width, out.height], [916, 1060])
    }

    func testPanoramaProportions() {
        let size = CGSize(width: 4000, height: 1000)
        XCTAssertEqual(FrameRenderer.insets(for: .white, imageSize: size), FrameInsets(top: 60, left: 60, bottom: 100, right: 60))
        let out = render(makeImage(width: 4000, height: 1000, r: 0, g: 0, b: 0), .white)
        XCTAssertEqual([out.width, out.height], [4120, 1160])
    }

    func testDateStampStrings() {
        XCTAssertEqual(DateStampFormat.yymmdd.string(for: date), "'24 03 07")
        XCTAssertEqual(DateStampFormat.ddmmyyyy.string(for: date), "07.03.2024")
    }

    func testDateStampDrawsOrange() {
        let out = render(makeImage(width: 1000, height: 750, r: 0, g: 0, b: 0), .plain, stamp: .yymmdd)
        var found = false
        for y in stride(from: 600, to: 750, by: 2) where !found {
            for x in stride(from: 800, to: 1000, by: 2) {
                let p = pixel(out, x: x, y: y)
                if p.r > 200 && p.b < 120 { found = true; break }
            }
        }
        XCTAssertTrue(found)
    }

    func testCenterCrop() {
        XCTAssertEqual(Cropper.centerCrop(CGSize(width: 4000, height: 3000), to: .r1x1), CGRect(x: 500, y: 0, width: 3000, height: 3000))
        XCTAssertEqual(Cropper.centerCrop(CGSize(width: 4000, height: 3000), to: .r3x4), CGRect(x: 0, y: 0, width: 4000, height: 3000))
        XCTAssertEqual(Cropper.centerCrop(CGSize(width: 3000, height: 4000), to: .r9x16), CGRect(x: 375, y: 0, width: 2250, height: 4000))
        XCTAssertEqual(Cropper.centerCrop(CGSize(width: 3000, height: 4000), to: .original), CGRect(x: 0, y: 0, width: 3000, height: 4000))
    }
}
