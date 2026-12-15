import CoreGraphics

struct LensChip: Equatable, Hashable {
    let label: String
    let zoomFactor: CGFloat
}

enum LensChipBuilder {
    /// Pure rule: which zoom chips this camera gets. See spec §6 "Device adaptation".
    static func chips(hasUltraWide: Bool, switchOverFactors: [CGFloat], mainSensorPixels: Int, isFront: Bool) -> [LensChip] {
        if isFront { return [LensChip(label: "1×", zoomFactor: 1)] }
        let base = hasUltraWide ? (switchOverFactors.first ?? 1) : 1
        var chips: [LensChip] = []
        if hasUltraWide { chips.append(LensChip(label: ".5×", zoomFactor: 1)) }
        chips.append(LensChip(label: "1×", zoomFactor: base))

        var tele: LensChip?
        if switchOverFactors.count >= (hasUltraWide ? 2 : 1), let last = switchOverFactors.last {
            tele = LensChip(label: label(last / base), zoomFactor: last)
        }
        if mainSensorPixels >= 24_000_000 && tele?.label != "2×" {
            chips.append(LensChip(label: "2×", zoomFactor: 2 * base))
        }
        if let tele { chips.append(tele) }
        return chips.sorted { $0.zoomFactor < $1.zoomFactor }
    }

    static func label(_ value: CGFloat) -> String {
        let r = (value * 10).rounded() / 10
        let text = r == r.rounded() ? String(Int(r)) : String(format: "%.1f", r)
        return text + "×"
    }
}

struct DeviceCapabilities: Equatable {
    var hasCamera: Bool
    var chips: [LensChip]
    var supportsProRAW: Bool
    var hasFlash: Bool
    var maxPhotoWidth: Int
    var maxPhotoHeight: Int
    var exposureBiasRange: ClosedRange<Float>
    var zoomRange: ClosedRange<CGFloat>
    var supportsFocusPoint: Bool

    static let none = DeviceCapabilities(
        hasCamera: false, chips: [], supportsProRAW: false, hasFlash: false,
        maxPhotoWidth: 0, maxPhotoHeight: 0, exposureBiasRange: 0...0, zoomRange: 1...1, supportsFocusPoint: false)

    /// The factor that displays as 1×.
    var baseZoom: CGFloat { chips.first { $0.label == "1×" }?.zoomFactor ?? 1 }
}
