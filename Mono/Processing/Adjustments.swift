import Foundation

/// User-tunable look parameters. Ranges are enforced by `clamped()`.
struct Adjustments: Equatable, Codable {
    var exposure = 0.0     // EV, -2…2
    var contrast = 0.0     // -1…1
    var fade = 0.0         // 0…1
    var temperature = 0.0  // -1 cool … 1 warm
    var tint = 0.0         // -1 green … 1 magenta
    var vignette = 0.0     // 0…1
    var grain = 0.0        // 0…1

    func clamped() -> Adjustments {
        func c(_ v: Double, _ lo: Double, _ hi: Double) -> Double { min(max(v, lo), hi) }
        return Adjustments(
            exposure: c(exposure, -2, 2), contrast: c(contrast, -1, 1), fade: c(fade, 0, 1),
            temperature: c(temperature, -1, 1), tint: c(tint, -1, 1),
            vignette: c(vignette, 0, 1), grain: c(grain, 0, 1))
    }

    static func + (a: Adjustments, b: Adjustments) -> Adjustments {
        Adjustments(
            exposure: a.exposure + b.exposure, contrast: a.contrast + b.contrast, fade: a.fade + b.fade,
            temperature: a.temperature + b.temperature, tint: a.tint + b.tint,
            vignette: a.vignette + b.vignette, grain: a.grain + b.grain
        ).clamped()
    }
}

struct FilmPreset: Identifiable, Equatable {
    let id: String
    let name: String
    let base: Adjustments
    let monochrome: Bool
    let saturation: Double
}

enum Presets {
    static let all: [FilmPreset] = [
        FilmPreset(id: "mono", name: "Mono",
                   base: Adjustments(contrast: 0.35, fade: 0.05, vignette: 0.25, grain: 0.3),
                   monochrome: true, saturation: 0),
        FilmPreset(id: "n1600", name: "N1600",
                   base: Adjustments(exposure: 0.1, contrast: 0.1, fade: 0.12, temperature: -0.35, tint: -0.1, vignette: 0.2, grain: 0.75),
                   monochrome: false, saturation: 0.8),
        FilmPreset(id: "p400", name: "P400",
                   base: Adjustments(exposure: 0.1, contrast: -0.1, fade: 0.15, temperature: 0.25, tint: 0.08, vignette: 0.1, grain: 0.25),
                   monochrome: false, saturation: 0.95),
        FilmPreset(id: "relic", name: "Relic",
                   base: Adjustments(contrast: -0.05, fade: 0.35, temperature: 0.45, tint: -0.15, vignette: 0.6, grain: 0.45),
                   monochrome: false, saturation: 0.7),
        FilmPreset(id: "warm", name: "Warm Analog",
                   base: Adjustments(exposure: 0.05, contrast: 0.05, fade: 0.2, temperature: 0.5, tint: 0.05, vignette: 0.15, grain: 0.3),
                   monochrome: false, saturation: 1.05),
    ]

    static func preset(id: String) -> FilmPreset {
        all.first { $0.id == id } ?? all[0]
    }
}
