import AVFoundation
import Foundation

/// Tuỳ chọn người dùng (UserDefaults). Khoá dùng chung với @AppStorage trong SettingsView.
enum AppPreferences {
    enum Key {
        static let videoFPS = "glowcam.videoFPS"
        static let useHEVC = "glowcam.useHEVC"
        static let autoSaveVideo = "glowcam.autoSaveVideo"
        static let mirrorFrontPhoto = "glowcam.mirrorFrontPhoto"
        static let showGrid = "glowcam.showGrid"
    }

    static func register() {
        UserDefaults.standard.register(defaults: [
            Key.videoFPS: 30,
            Key.useHEVC: false,
            Key.autoSaveVideo: false,
            Key.mirrorFrontPhoto: true,
        ])
    }

    /// 30 hoặc 60 – 60 fps cho nhiều khung hơn khi chọn ảnh từ video.
    static var videoFPS: Int { UserDefaults.standard.integer(forKey: Key.videoFPS) == 60 ? 60 : 30 }
    static var useHEVC: Bool { UserDefaults.standard.bool(forKey: Key.useHEVC) }
    static var autoSaveVideo: Bool { UserDefaults.standard.bool(forKey: Key.autoSaveVideo) }
    static var mirrorFrontPhoto: Bool { UserDefaults.standard.bool(forKey: Key.mirrorFrontPhoto) }

    static var videoCodec: AVVideoCodecType { useHEVC ? .hevc : .h264 }

    /// Bitrate gợi ý theo codec / fps / số pixel.
    static func bitrate(width: Int, height: Int, fps: Int, hevc: Bool) -> Int {
        let base = Double(width * height) * Double(fps) * 0.18     // ~11 Mbps cho 1080p30 H.264
        return Int(hevc ? base * 0.6 : base)
    }
}
