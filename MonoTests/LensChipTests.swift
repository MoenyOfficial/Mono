import XCTest
@testable import Mono

final class LensChipTests: XCTestCase {
    private func labels(_ c: [LensChip]) -> [String] { c.map(\.label) }

    func testSingleWide() {
        XCTAssertEqual(labels(LensChipBuilder.chips(hasUltraWide: false, switchOverFactors: [], mainSensorPixels: 12_000_000, isFront: false)), ["1×"])
    }

    func testDualWide() {
        let c = LensChipBuilder.chips(hasUltraWide: true, switchOverFactors: [2], mainSensorPixels: 12_000_000, isFront: false)
        XCTAssertEqual(labels(c), [".5×", "1×"])
        XCTAssertEqual(c.map(\.zoomFactor), [1, 2])
    }

    func testTriple48MP() {
        let c = LensChipBuilder.chips(hasUltraWide: true, switchOverFactors: [2, 6], mainSensorPixels: 48_000_000, isFront: false)
        XCTAssertEqual(labels(c), [".5×", "1×", "2×", "3×"])
        XCTAssertEqual(c.map(\.zoomFactor), [1, 2, 4, 6])
    }

    func testTriple5x() {
        let c = LensChipBuilder.chips(hasUltraWide: true, switchOverFactors: [2, 10], mainSensorPixels: 48_000_000, isFront: false)
        XCTAssertEqual(labels(c), [".5×", "1×", "2×", "5×"])
    }

    func testDualTele2x() {
        let c = LensChipBuilder.chips(hasUltraWide: false, switchOverFactors: [2], mainSensorPixels: 12_000_000, isFront: false)
        XCTAssertEqual(labels(c), ["1×", "2×"])
    }

    func testFront() {
        XCTAssertEqual(labels(LensChipBuilder.chips(hasUltraWide: true, switchOverFactors: [2, 6], mainSensorPixels: 48_000_000, isFront: true)), ["1×"])
    }
}
