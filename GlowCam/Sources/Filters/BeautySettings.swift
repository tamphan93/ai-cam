import Foundation

/// Các tính năng làm đẹp, mỗi cái có thanh trượt 0...1.
enum BeautyFeature: String, CaseIterable, Identifiable, Codable {
    case smoothing, whitening, rosy, slim, bigEyes

    var id: String { rawValue }

    var title: String {
        switch self {
        case .smoothing: return "Mịn da"
        case .whitening: return "Trắng da"
        case .rosy: return "Hồng hào"
        case .slim: return "Gọn mặt"
        case .bigEyes: return "Mắt to"
        }
    }

    var icon: String {
        switch self {
        case .smoothing: return "drop"
        case .whitening: return "sun.max"
        case .rosy: return "heart"
        case .slim: return "face.smiling"
        case .bigEyes: return "eye"
        }
    }
}

struct BeautySettings: Equatable, Codable {
    var smoothing: Double = 0.5
    var whitening: Double = 0.3
    var rosy: Double = 0.2
    var slim: Double = 0.2
    var bigEyes: Double = 0.2
    var filter: FilterPreset = .none
    var filterIntensity: Double = 0.8

    /// Mặc định khi mở camera.
    static let `default` = BeautySettings()

    /// Tắt hết – dùng cho trình sửa ảnh (khung hình từ video đã làm đẹp sẵn).
    static let off = BeautySettings(smoothing: 0, whitening: 0, rosy: 0, slim: 0, bigEyes: 0,
                                    filter: .none, filterIntensity: 0.8)

    subscript(feature: BeautyFeature) -> Double {
        get {
            switch feature {
            case .smoothing: return smoothing
            case .whitening: return whitening
            case .rosy: return rosy
            case .slim: return slim
            case .bigEyes: return bigEyes
            }
        }
        set {
            switch feature {
            case .smoothing: smoothing = newValue
            case .whitening: whitening = newValue
            case .rosy: rosy = newValue
            case .slim: slim = newValue
            case .bigEyes: bigEyes = newValue
            }
        }
    }

    // MARK: Lưu lại giữa các lần mở app
    private static let storageKey = "glowcam.beautySettings"

    static func load() -> BeautySettings {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let s = try? JSONDecoder().decode(BeautySettings.self, from: data) else { return .default }
        return s
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: Self.storageKey)
        }
    }
}
