import Foundation

struct LookSuggestion: Equatable {
    let presetID: String
    let frame: FrameStyle
}

enum LookSuggester {
    static let nightLuminance = 0.18
    static let landscapeLabels: Set<String> = ["landscape", "mountain", "beach", "sky", "sunset_sunrise", "forest", "lake", "field", "outdoor"]
    static let foodLabels: Set<String> = ["food", "dessert", "baked_goods", "fruit", "meal"]

    /// First matching rule wins: night, portrait, food, landscape, else Mono + Specs.
    static func suggest(labels: [String: Float], faceCount: Int, meanLuminance: Double) -> LookSuggestion {
        func any(_ set: Set<String>) -> Bool { set.contains { (labels[$0] ?? 0) >= 0.3 } }
        if meanLuminance < nightLuminance || (labels["night_sky"] ?? 0) >= 0.3 { return LookSuggestion(presetID: "n1600", frame: .black) }
        if faceCount >= 1 { return LookSuggestion(presetID: "p400", frame: .white) }
        if any(foodLabels) { return LookSuggestion(presetID: "warm", frame: .white) }
        if any(landscapeLabels) { return LookSuggestion(presetID: "warm", frame: .paper) }
        return LookSuggestion(presetID: "mono", frame: .specs)
    }
}
