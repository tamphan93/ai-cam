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
        static let maxRecordSeconds = "glowcam.maxRecordSeconds"
        static let watermarkMode = "glowcam.watermarkMode"
        static let watermarkText = "glowcam.watermarkText"
        static let smileShutter = "glowcam.smileShutter"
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

    /// Giới hạn độ dài quay (giây), 0 = không giới hạn.
    static var maxRecordSeconds: Int { UserDefaults.standard.integer(forKey: Key.maxRecordSeconds) }

    static var watermarkMode: Watermark.Mode {
        Watermark.Mode(rawValue: UserDefaults.standard.integer(forKey: Key.watermarkMode)) ?? .off
    }
    static var watermarkText: String { UserDefaults.standard.string(forKey: Key.watermarkText) ?? "" }

    static var smileShutter: Bool { UserDefaults.standard.bool(forKey: Key.smileShutter) }

    static var videoCodec: AVVideoCodecType { useHEVC ? .hevc : .h264 }

    /// Bitrate gợi ý theo codec / fps / số pixel.
    static func bitrate(width: Int, height: Int, fps: Int, hevc: Bool) -> Int {
        let base = Double(width * height) * Double(fps) * 0.18     // ~11 Mbps cho 1080p30 H.264
        return Int(hevc ? base * 0.6 : base)
    }
}

/// Giới hạn thời lượng quay (kiểu video ngắn).
enum RecordingLimit {
    static let options = [0, 15, 30, 60]

    static func label(_ seconds: Int) -> String { seconds == 0 ? "Không giới hạn" : "\(seconds) giây" }

    /// Tiến độ 0...1, nil nếu không giới hạn.
    static func progress(elapsed: TimeInterval, limit: Int) -> Double? {
        guard limit > 0 else { return nil }
        return min(max(elapsed / Double(limit), 0), 1)
    }

    static func shouldStop(elapsed: TimeInterval, limit: Int) -> Bool {
        limit > 0 && elapsed >= Double(limit)
    }
}
