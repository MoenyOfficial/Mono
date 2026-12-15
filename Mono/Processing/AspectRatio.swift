import CoreGraphics

enum AspectRatio: String, CaseIterable, Codable {
    case r3x4, r4x5, r1x1, r9x16, original

    /// Portrait width/height; inverted for landscape images.
    var widthOverHeight: CGFloat? {
        switch self {
        case .r3x4: return 3.0 / 4
        case .r4x5: return 4.0 / 5
        case .r1x1: return 1
        case .r9x16: return 9.0 / 16
        case .original: return nil
        }
    }

    var label: String {
        switch self {
        case .r3x4: return "3:4"
        case .r4x5: return "4:5"
        case .r1x1: return "1:1"
        case .r9x16: return "9:16"
        case .original: return "Original"
        }
    }
}

enum Cropper {
    /// Largest centred rect of the aspect, in pixels, top-left origin.
    static func centerCrop(_ size: CGSize, to aspect: AspectRatio) -> CGRect {
        let full = CGRect(origin: .zero, size: size)
        guard var ratio = aspect.widthOverHeight, size.width > 0, size.height > 0 else { return full }
        if size.width > size.height { ratio = 1 / ratio }
        var w = size.width, h = size.height
        if w / h > ratio { w = (h * ratio).rounded() } else { h = (w / ratio).rounded() }
        return CGRect(x: ((size.width - w) / 2).rounded(), y: ((size.height - h) / 2).rounded(), width: w, height: h)
    }
}
