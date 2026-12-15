import CoreGraphics
import CoreImage
import ImageIO
import UniformTypeIdentifiers
@testable import Mono

private let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

private func context(width: Int, height: Int) -> CGContext {
    CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
              space: sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
}

func makeImage(width: Int, height: Int, r: UInt8, g: UInt8, b: UInt8) -> CGImage {
    let ctx = context(width: width, height: height)
    ctx.setFillColor(red: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: 1)
    ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
    return ctx.makeImage()!
}

/// Horizontal ramp through red → green → blue.
func makeGradient(width: Int, height: Int) -> CGImage {
    let ctx = context(width: width, height: height)
    let colors = [CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1),
                  CGColor(srgbRed: 0, green: 1, blue: 0, alpha: 1),
                  CGColor(srgbRed: 0, green: 0, blue: 1, alpha: 1)] as CFArray
    let gradient = CGGradient(colorsSpace: sRGB, colors: colors, locations: [0, 0.5, 1])!
    ctx.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: width, y: 0), options: [])
    return ctx.makeImage()!
}

/// Reads one pixel, top-left origin.
func pixel(_ img: CGImage, x: Int, y: Int) -> (r: UInt8, g: UInt8, b: UInt8) {
    let ctx = context(width: img.width, height: img.height)
    ctx.draw(img, in: CGRect(x: 0, y: 0, width: img.width, height: img.height))
    let data = ctx.data!.assumingMemoryBound(to: UInt8.self)
    let i = y * ctx.bytesPerRow + x * 4
    return (data[i], data[i + 1], data[i + 2])
}

func render(_ image: CIImage) -> CGImage {
    FilmProcessor.shared.context.createCGImage(image, from: image.extent, format: .RGBA8, colorSpace: sRGB)!
}

/// Writes a JPEG with the given ImageIO properties (e.g. Exif/TIFF dictionaries, Orientation).
func makeJPEG(width: Int, height: Int, properties: [CFString: Any] = [:]) -> Data {
    let data = NSMutableData()
    let dest = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, makeImage(width: width, height: height, r: 120, g: 140, b: 160), properties as CFDictionary)
    CGImageDestinationFinalize(dest)
    return data as Data
}
