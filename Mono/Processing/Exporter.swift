import CoreImage
import Foundation
import ImageIO
import UniformTypeIdentifiers

struct EditState: Equatable, Codable {
    var presetID = "mono"
    var user = Adjustments()
    var frame: FrameStyle = .white
    var dateStamp: DateStampFormat? = nil
    var aspect: AspectRatio = .original
    /// 0…1, top-left origin, relative to the upright image.
    var cropNormalized = CGRect(x: 0, y: 0, width: 1, height: 1)
}

enum ExportError: Error { case unreadable, encodeFailed }

enum Exporter {
    /// crop → film → date stamp → frame. Shared by the editor preview and the full-res export.
    static func compose(_ upright: CGImage, edit: EditState, metadata: PhotoMetadata, frameNumber: Int) -> CGImage {
        let size = CGSize(width: upright.width, height: upright.height)
        let c = edit.cropNormalized
        let crop = CGRect(x: c.minX * size.width, y: c.minY * size.height,
                          width: c.width * size.width, height: c.height * size.height)
            .integral.intersection(CGRect(origin: .zero, size: size))
        let cropped = upright.cropping(to: crop) ?? upright

        let preset = Presets.preset(id: edit.presetID)
        let ci = FilmProcessor.shared.apply(preset, edit.user, to: CIImage(cgImage: cropped))
        let filmed = FilmProcessor.shared.context.createCGImage(ci, from: ci.extent) ?? cropped

        return FrameRenderer.render(
            photo: filmed, style: edit.frame, dateStamp: edit.dateStamp,
            date: metadata.captureDate ?? Date(),
            specsText: ExifExtractor.specsLine(metadata, lookName: preset.name),
            frameNumber: frameNumber)
    }

    static func render(_ data: Data, edit: EditState, frameNumber: Int) throws -> (image: Data, uti: String) {
        let meta = ExifExtractor.metadata(from: data)
        // Scoped so the full-size decode is released before encoding.
        let composed: CGImage? = autoreleasepool {
            guard let upright = ImageLoader.upright(data) else { return nil }
            return compose(upright, edit: edit, metadata: meta, frameNumber: frameNumber)
        }
        guard let out = composed else { throw ExportError.unreadable }

        let types = CGImageDestinationCopyTypeIdentifiers() as? [String] ?? []
        let uti = types.contains(UTType.heic.identifier) ? UTType.heic.identifier : UTType.jpeg.identifier
        let buffer = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(buffer, uti as CFString, 1, nil) else { throw ExportError.encodeFailed }

        var props = meta.properties
        props.removeValue(forKey: kCGImagePropertyPixelWidth)
        props.removeValue(forKey: kCGImagePropertyPixelHeight)
        props[kCGImagePropertyOrientation] = 1
        if var tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any] {
            tiff[kCGImagePropertyTIFFOrientation] = 1
            props[kCGImagePropertyTIFFDictionary] = tiff
        }
        if var exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any] {
            exif[kCGImagePropertyExifPixelXDimension] = out.width
            exif[kCGImagePropertyExifPixelYDimension] = out.height
            props[kCGImagePropertyExifDictionary] = exif
        }
        props[kCGImageDestinationLossyCompressionQuality] = 0.92

        CGImageDestinationAddImage(dest, out, props as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { throw ExportError.encodeFailed }
        return (buffer as Data, uti)
    }
}
