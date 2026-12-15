import Foundation

/// UserDefaults keys, used with @AppStorage in views and directly in models.
enum AppSettings {
    static let flashMode = "flashMode"
    static let aspect = "aspect"
    static let rawEnabled = "rawEnabled"
    static let guideEnabled = "guideEnabled"
    static let lastPresetID = "lastPresetID"
    static let lastFrame = "lastFrame"
    static let dateStampFormat = "dateStampFormat"
    static let negativeFrameCounter = "negativeFrameCounter"

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            guideEnabled: true,
            negativeFrameCounter: 1,
            flashMode: "auto",
            aspect: AspectRatio.r3x4.rawValue,
        ])
    }
}
