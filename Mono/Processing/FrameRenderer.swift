import CoreImage
import CoreText
import UIKit

enum FrameStyle: String, CaseIterable, Codable {
    case plain, white, paper, black, negative, specs

    var label: String { rawValue.capitalized }
}

enum DateStampFormat: String, CaseIterable, Codable {
    case yymmdd, ddmmyyyy

    func string(for date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        let y = c.year ?? 0, m = c.month ?? 0, d = c.day ?? 0
        switch self {
        case .yymmdd: return String(format: "'%02d %02d %02d", y % 100, m, d)
        case .ddmmyyyy: return String(format: "%02d.%02d.%04d", d, m, y)
        }
    }
}

struct FrameInsets: Equatable {
    var top, left, bottom, right: Int
}

enum FrameRenderer {
    private static let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

    static func insets(for style: FrameStyle, imageSize: CGSize) -> FrameInsets {
        let s = min(imageSize.width, imageSize.height)
        func p(_ f: Double) -> Int { Int((f * s).rounded()) }
        switch style {
        case .plain: return FrameInsets(top: 0, left: 0, bottom: 0, right: 0)
        case .white, .paper: return FrameInsets(top: p(0.06), left: p(0.06), bottom: p(0.10), right: p(0.06))
        case .black: return FrameInsets(top: p(0.06), left: p(0.06), bottom: p(0.06), right: p(0.06))
        case .specs: return FrameInsets(top: p(0.05), left: p(0.05), bottom: p(0.16), right: p(0.05))
        case .negative:
            let long = p(0.11), short = p(0.04)
            return imageSize.width >= imageSize.height
                ? FrameInsets(top: long, left: short, bottom: long, right: short)
                : FrameInsets(top: short, left: long, bottom: short, right: long)
        }
    }

    static func render(photo: CGImage, style: FrameStyle, dateStamp: DateStampFormat?, date: Date,
                       specsText: String, frameNumber: Int) -> CGImage {
        let pw = photo.width, ph = photo.height
        let size = CGSize(width: pw, height: ph)
        let s = CGFloat(min(pw, ph))
        let i = insets(for: style, imageSize: size)
        let w = pw + i.left + i.right, h = ph + i.top + i.bottom

        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: sRGB,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return photo }
        let full = CGRect(x: 0, y: 0, width: w, height: h)
        // Photo rect in CoreGraphics (bottom-left origin) coordinates.
        let photoRect = CGRect(x: i.left, y: i.bottom, width: pw, height: ph)

        switch style {
        case .plain: break
        case .white, .specs: fill(ctx, full, hex: 0xFFFFFF)
        case .paper:
            fill(ctx, full, hex: 0xF3EEE3)
            if let noise = paperNoise {
                ctx.saveGState()
                ctx.setAlpha(0.04)
                ctx.clip(to: full)
                // A small tile repeated, instead of a full-size noise image (saves ~250MB at 48MP).
                ctx.draw(noise, in: CGRect(x: 0, y: 0, width: noise.width, height: noise.height), byTiling: true)
                ctx.restoreGState()
            }
        case .black: fill(ctx, full, hex: 0x0B0B0B)
        case .negative: fill(ctx, full, hex: 0x121212)
        }

        ctx.draw(photo, in: photoRect)

        if let dateStamp {
            drawDateStamp(ctx, text: dateStamp.string(for: date), photoRect: photoRect, s: s)
        }
        if style == .negative {
            drawNegative(ctx, canvas: full, photoRect: photoRect, landscape: pw >= ph, s: s, frameNumber: frameNumber)
        }
        if style == .specs {
            drawSpecs(ctx, text: specsText, canvasWidth: CGFloat(w), bandHeight: CGFloat(i.bottom), inset: CGFloat(i.left), s: s)
        }
        return ctx.makeImage() ?? photo
    }

    // MARK: - Pieces

    private static func color(_ hex: Int) -> CGColor {
        CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }

    private static func fill(_ ctx: CGContext, _ rect: CGRect, hex: Int) {
        ctx.setFillColor(color(hex))
        ctx.fill(rect)
    }

    private static let paperNoise: CGImage? = makeNoiseTile(size: 256)

    private static func makeNoiseTile(size: Int) -> CGImage? {
        let width = size, height = size
        let m = CIFilter(name: "CIColorMatrix")!
        m.setValue(CIFilter(name: "CIRandomGenerator")!.outputImage, forKey: kCIInputImageKey)
        let g = CIVector(x: 0, y: 1, z: 0, w: 0)
        m.setValue(g, forKey: "inputRVector"); m.setValue(g, forKey: "inputGVector"); m.setValue(g, forKey: "inputBVector")
        m.setValue(CIVector(x: 0, y: 0, z: 0, w: 0), forKey: "inputAVector")
        m.setValue(CIVector(x: 0, y: 0, z: 0, w: 1), forKey: "inputBiasVector")
        guard let out = m.outputImage?.cropped(to: CGRect(x: 0, y: 0, width: width, height: height)) else { return nil }
        return FilmProcessor.shared.context.createCGImage(out, from: out.extent)
    }

    private static func line(_ text: String, font: UIFont, hex: Int) -> CTLine {
        let attr = NSAttributedString(string: text, attributes: [
            .font: font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color(hex),
        ])
        return CTLineCreateWithAttributedString(attr)
    }

    private static func width(of line: CTLine) -> CGFloat {
        CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
    }

    private static func drawDateStamp(_ ctx: CGContext, text: String, photoRect: CGRect, s: CGFloat) {
        let font = UIFont.monospacedSystemFont(ofSize: 0.035 * s, weight: .semibold)
        let l = line(text, font: font, hex: 0xFF8A1E)
        ctx.saveGState()
        ctx.setShadow(offset: .zero, blur: 0.006 * s, color: color(0xFF8A1E))
        ctx.textPosition = CGPoint(x: photoRect.maxX - 0.04 * s - width(of: l), y: photoRect.minY + 0.04 * s)
        CTLineDraw(l, ctx)
        ctx.restoreGState()
    }

    private static func drawSpecs(_ ctx: CGContext, text: String, canvasWidth: CGFloat, bandHeight: CGFloat, inset: CGFloat, s: CGFloat) {
        var size = 0.032 * s
        var l = line(text, font: .monospacedDigitSystemFont(ofSize: size, weight: .regular), hex: 0x1A1A1A)
        let maxWidth = canvasWidth - 2 * inset
        if width(of: l) > maxWidth {
            size *= maxWidth / width(of: l)
            l = line(text, font: .monospacedDigitSystemFont(ofSize: size, weight: .regular), hex: 0x1A1A1A)
        }
        ctx.textPosition = CGPoint(x: (canvasWidth - width(of: l)) / 2, y: (bandHeight - size * 0.7) / 2)
        CTLineDraw(l, ctx)
    }

    private static func drawNegative(_ ctx: CGContext, canvas: CGRect, photoRect: CGRect, landscape: Bool, s: CGFloat, frameNumber: Int) {
        let holeAlong = 0.04 * s, holeAcross = 0.026 * s, pitch = 0.08 * s
        ctx.setFillColor(color(0xE8E4DA))
        // Strips run along the long side: top/bottom for landscape, left/right for portrait.
        let length = landscape ? canvas.width : canvas.height
        let stripDepth = landscape ? photoRect.minY : photoRect.minX
        let holeOffset = stripDepth * 0.3 - holeAcross / 2  // from the outer edge
        var pos = (length.truncatingRemainder(dividingBy: pitch) + pitch - holeAlong) / 2
        while pos + holeAlong <= length {
            for outer in [true, false] {
                let across = outer ? holeOffset : (landscape ? canvas.height : canvas.width) - holeOffset - holeAcross
                let r = landscape
                    ? CGRect(x: pos, y: across, width: holeAlong, height: holeAcross)
                    : CGRect(x: across, y: pos, width: holeAcross, height: holeAlong)
                ctx.addPath(CGPath(roundedRect: r, cornerWidth: holeAcross * 0.25, cornerHeight: holeAcross * 0.25, transform: nil))
            }
            pos += pitch
        }
        ctx.fillPath()

        let l = line("MONO  ▸ \(frameNumber)", font: .monospacedSystemFont(ofSize: 0.022 * s, weight: .bold), hex: 0xD98A2B)
        let textAcross = stripDepth * 0.62  // inner part of the bottom/left strip
        ctx.saveGState()
        if landscape {
            ctx.textPosition = CGPoint(x: photoRect.minX + 0.04 * s, y: textAcross)
            CTLineDraw(l, ctx)
        } else {
            ctx.translateBy(x: textAcross, y: photoRect.minY + 0.04 * s)
            ctx.rotate(by: .pi / 2)
            ctx.textPosition = .zero
            CTLineDraw(l, ctx)
        }
        ctx.restoreGState()
    }
}
