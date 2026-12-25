import SwiftUI

@main
struct GlowCamApp: App {
    init() {
        AppPreferences.register()
        // Lần chạy trước có thể để lại video tạm; dọn khi mở app.
        DispatchQueue.global(qos: .utility).async { TempFiles.cleanup() }
    }

    var body: some Scene {
        WindowGroup {
            CameraView()
                .preferredColorScheme(.dark)
        }
    }
}
