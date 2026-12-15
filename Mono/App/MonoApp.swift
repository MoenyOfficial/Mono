import SwiftUI

@main
struct MonoApp: App {
    var body: some Scene {
        WindowGroup {
            ZStack {
                Color.monoBackground.ignoresSafeArea()
                Text("Mono").foregroundStyle(.white)
            }
            .preferredColorScheme(.dark)
        }
    }
}

extension Color {
    static let monoBackground = Color(red: 10 / 255, green: 10 / 255, blue: 10 / 255)
    static let monoSurface = Color(red: 20 / 255, green: 20 / 255, blue: 20 / 255)
}
