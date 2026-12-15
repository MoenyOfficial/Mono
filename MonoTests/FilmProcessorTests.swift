import XCTest
import CoreImage
@testable import Mono

final class FilmProcessorTests: XCTestCase {
    private let neutral = FilmPreset(id: "test", name: "Test", base: Adjustments(), monochrome: false, saturation: 1)

    private func samples(_ img: CGImage) -> [(r: UInt8, g: UInt8, b: UInt8)] {
        (0..<10).map { i in pixel(img, x: 5 + i * (img.width - 10) / 10, y: img.height / 2) }
    }

    func testPresetOrderAndNames() {
        XCTAssertEqual(Presets.all.map(\.id), ["mono", "n1600", "p400", "relic", "warm"])
        XCTAssertEqual(Presets.all.map(\.name), ["Mono", "N1600", "P400", "Relic", "Warm Analog"])
        XCTAssertEqual(Presets.preset(id: "nope").id, "mono")
    }

    func testOutputKeepsExtent() {
        let input = CIImage(cgImage: makeImage(width: 300, height: 200, r: 100, g: 120, b: 140))
        for preset in Presets.all {
            XCTAssertEqual(FilmProcessor.shared.apply(preset, Adjustments(), to: input).extent, input.extent, preset.id)
        }
    }

    func testMonoIsMonochrome() {
        let input = CIImage(cgImage: makeGradient(width: 300, height: 100))
        let out = render(FilmProcessor.shared.apply(Presets.preset(id: "mono"), Adjustments(), to: input))
        for p in samples(out) {
            XCTAssertLessThanOrEqual(Int(max(p.r, p.g, p.b)) - Int(min(p.r, p.g, p.b)), 2, "\(p)")
        }
    }

    func testWarmTemperatureWarms() {
        let input = CIImage(cgImage: makeImage(width: 100, height: 100, r: 128, g: 128, b: 128))
        let out = render(FilmProcessor.shared.apply(neutral, Adjustments(temperature: 1), to: input))
        let p = pixel(out, x: 50, y: 50)
        XCTAssertGreaterThan(Int(p.r), Int(p.b) + 10, "\(p)")
    }

    func testZeroGrainIsDeterministicAndFlat() {
        let input = CIImage(cgImage: makeImage(width: 200, height: 100, r: 128, g: 128, b: 128))
        let s = samples(render(FilmProcessor.shared.apply(neutral, Adjustments(), to: input)))
        XCTAssertTrue(s.allSatisfy { $0 == s[0] })
    }

    func testGrainAddsNoise() {
        let input = CIImage(cgImage: makeImage(width: 200, height: 100, r: 128, g: 128, b: 128))
        let s = samples(render(FilmProcessor.shared.apply(neutral, Adjustments(grain: 1), to: input)))
        XCTAssertFalse(s.allSatisfy { $0 == s[0] })
    }
}
