import SwiftUI

@main
struct MonoApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var camera: CameraManager

    init() {
        AppSettings.registerDefaults()
        _camera = State(initialValue: CameraManager())
    }

    var body: some Scene {
        WindowGroup {
            ViewfinderView(camera: camera)
                .preferredColorScheme(.dark)
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            switch phase {
            case .active: camera.start()
            case .background: camera.stop()
            default: break
            }
        }
    }
}

extension Color {
    static let monoBackground = Color(red: 10 / 255, green: 10 / 255, blue: 10 / 255)
    static let monoSurface = Color(red: 20 / 255, green: 20 / 255, blue: 20 / 255)
}
