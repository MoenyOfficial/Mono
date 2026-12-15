import CoreImage
import CoreImage.CIFilterBuiltins

/// The film-look chain. The same function serves preview and full-resolution export.
final class FilmProcessor {
    static let shared = FilmProcessor()
    let context = CIContext(options: [.cacheIntermediates: false])

    func apply(_ preset: FilmPreset, _ user: Adjustments, to image: CIImage) -> CIImage {
        let a = preset.base + user
        let extent = image.extent
        let shortSide = min(extent.width, extent.height)
        var img = image

        if a.exposure != 0 {
            let f = CIFilter.exposureAdjust()
            f.inputImage = img
            f.ev = Float(a.exposure)
            img = f.outputImage ?? img
        }

        if a.temperature != 0 || a.tint != 0 {
            let f = CIFilter.temperatureAndTint()
            f.inputImage = img
            f.neutral = CIVector(x: 6500, y: 0)
            // Lower target temperature reads the scene as cooler-lit, so the output warms up.
            f.targetNeutral = CIVector(x: 6500 - 1500 * a.temperature, y: -50 * a.tint)
            img = f.outputImage ?? img
        }

        let saturation = preset.monochrome ? 0 : preset.saturation
        if a.contrast != 0 || saturation != 1 {
            let f = CIFilter.colorControls()
            f.inputImage = img
            f.contrast = Float(1 + a.contrast * 0.5)
            f.saturation = Float(saturation)
            f.brightness = 0
            img = f.outputImage ?? img
        }

        if a.fade != 0 {
            let lift = 0.25 * a.fade
            let f = CIFilter.toneCurve()
            f.inputImage = img
            f.point0 = CGPoint(x: 0, y: lift)
            f.point1 = CGPoint(x: 0.25, y: lift + 0.25 * (1 - lift))
            f.point2 = CGPoint(x: 0.5, y: lift + 0.5 * (1 - lift))
            f.point3 = CGPoint(x: 0.75, y: lift + 0.75 * (1 - lift))
            f.point4 = CGPoint(x: 1, y: 1)
            img = f.outputImage ?? img
        }

        if a.vignette != 0 {
            let f = CIFilter.vignetteEffect()
            f.inputImage = img
            f.center = CGPoint(x: extent.midX, y: extent.midY)
            f.radius = Float(shortSide * 0.75)
            f.intensity = Float(a.vignette)
            f.falloff = 0.5
            img = f.outputImage ?? img
        }

        if a.grain != 0 {
            img = addGrain(to: img, amount: a.grain, extent: extent, shortSide: shortSide)
        }

        return img.cropped(to: extent)
    }

    private func addGrain(to image: CIImage, amount: Double, extent: CGRect, shortSide: CGFloat) -> CIImage {
        // Grain is scaled with image size so it reads the same in a 2048px preview and a 48MP export.
        let scale = max(1, shortSide / 1500)
        let mono = CIFilter.colorMatrix()
        mono.inputImage = CIFilter.randomGenerator().outputImage
        let w = CIVector(x: 0, y: 1, z: 0, w: 0)
        mono.rVector = w
        mono.gVector = w
        mono.bVector = w
        mono.aVector = CIVector(x: 0, y: 0, z: 0, w: 0)
        mono.biasVector = CIVector(x: 0, y: 0, z: 0, w: CGFloat(amount * 0.35))
        guard let noise = mono.outputImage?
            .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            .transformed(by: CGAffineTransform(translationX: extent.minX, y: extent.minY))
            .cropped(to: extent) else { return image }

        let blend = CIFilter.softLightBlendMode()
        blend.inputImage = noise
        blend.backgroundImage = image
        return blend.outputImage ?? image
    }
}
