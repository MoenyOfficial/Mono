import CoreImage
import Foundation
import ImageIO

struct PhotoMetadata {
    var model: String?
    var focalLength35mm: Double?
    var aperture: Double?
    var exposureTime: Double?
    var iso: Int?
    var captureDate: Date?
    /// Raw ImageIO properties, carried into exports.
    var properties: [CFString: Any] = [:]
}

enum ExifExtractor {
    static func metadata(from data: Data) -> PhotoMetadata {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any]
        else { return PhotoMetadata() }

        let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any] ?? [:]
        let tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any] ?? [:]

        var m = PhotoMetadata(properties: props)
        m.model = (tiff[kCGImagePropertyTIFFModel] as? String)?.trimmingCharacters(in: .whitespaces)
        m.focalLength35mm = (exif[kCGImagePropertyExifFocalLenIn35mmFilm] as? NSNumber)?.doubleValue
        m.aperture = (exif[kCGImagePropertyExifFNumber] as? NSNumber)?.doubleValue
        m.exposureTime = (exif[kCGImagePropertyExifExposureTime] as? NSNumber)?.doubleValue
        m.iso = (exif[kCGImagePropertyExifISOSpeedRatings] as? [NSNumber])?.first?.intValue
        if let s = exif[kCGImagePropertyExifDateTimeOriginal] as? String {
            m.captureDate = exifDateFormatter.date(from: s)
        }
        return m
    }

    static func shutterString(_ seconds: Double) -> String {
        if seconds < 1 { return "1/\(Int((1 / seconds).rounded()))s" }
        return trimmed(seconds) + "s"
    }

    static func specsLine(_ m: PhotoMetadata, lookName: String) -> String {
        var parts: [String] = []
        if let v = m.model, !v.isEmpty { parts.append(v) }
        if let v = m.focalLength35mm, v > 0 { parts.append("\(Int(v.rounded()))mm") }
        if let v = m.aperture, v > 0 { parts.append("f/" + trimmed(v)) }
        if let v = m.exposureTime, v > 0 { parts.append(shutterString(v)) }
        if let v = m.iso, v > 0 { parts.append("ISO \(v)") }
        parts.append(lookName)
        return parts.joined(separator: " · ")
    }

    /// One decimal, trailing ".0" dropped.
    private static func trimmed(_ v: Double) -> String {
        let r = (v * 10).rounded() / 10
        return r == r.rounded() ? String(Int(r)) : String(format: "%.1f", r)
    }

    private static let exifDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy:MM:dd HH:mm:ss"
        f.timeZone = .current
        return f
    }()
}

enum ImageLoader {
    /// Full resolution with EXIF orientation applied.
    static func upright(_ data: Data) -> CGImage? {
        // ImageIO decode at full size: one 8-bit buffer, no CoreImage float intermediates (matters at 48MP).
        guard let src = CGImageSourceCreateWithData(data as CFData, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
              let w = (props[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
              let h = (props[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue
        else { return nil }
        return thumbnail(data, maxPixel: max(w, h))
    }

    static func thumbnail(_ data: Data, maxPixel: Int = 2048) -> CGImage? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ]
        return CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary)
    }
}
