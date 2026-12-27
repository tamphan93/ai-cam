import Foundation

/// Các tính năng làm đẹp, mỗi cái có thanh trượt 0...1.
enum BeautyFeature: String, CaseIterable, Identifiable, Codable {
    case smoothing, whitening, rosy, slim, bigEyes, lipstick, blush, sharpen, bokeh, eyeBright, teeth, night

    var id: String { rawValue }

    var title: String {
        switch self {
        case .smoothing: return "Mịn da"
        case .whitening: return "Trắng da"
        case .rosy: return "Hồng hào"
        case .slim: return "Gọn mặt"
        case .bigEyes: return "Mắt to"
        case .lipstick: return "Son môi"
        case .blush: return "Má hồng"
        case .sharpen: return "Làm nét"
        case .bokeh: return "Xoá phông"
        case .eyeBright: return "Sáng mắt"
        case .teeth: return "Trắng răng"
        case .night: return "Chế độ đêm"
        }
    }

    var icon: String {
        switch self {
        case .smoothing: return "drop"
        case .whitening: return "sun.max"
        case .rosy: return "heart"
        case .slim: return "face.smiling"
        case .bigEyes: return "eye"
        case .lipstick: return "mouth"
        case .blush: return "circle.hexagongrid"
        case .sharpen: return "camera.aperture"
        case .bokeh: return "person.and.background.dotted"
        case .eyeBright: return "eye.circle"
        case .teeth: return "mouth.fill"
        case .night: return "moon.stars"
        }
    }
}

struct BeautySettings: Equatable, Codable {
    var smoothing: Double = 0.5
    var whitening: Double = 0.3
    var rosy: Double = 0.2
    var slim: Double = 0.2
    var bigEyes: Double = 0.2
    var lipstick: Double = 0
    var lipColor: LipColor = .rose
    var blush: Double = 0
    var sharpen: Double = 0
    var bokeh: Double = 0
    var eyeBright: Double = 0
    var teeth: Double = 0
    var night: Double = 0
    var sticker: StickerKind = .none
    var filter: FilterPreset = .none
    var filterIntensity: Double = 0.8

    /// Mặc định khi mở camera.
    static let `default` = BeautySettings()

    /// Tắt hết – dùng cho trình sửa ảnh (khung hình từ video đã làm đẹp sẵn).
    static let off = BeautySettings(smoothing: 0, whitening: 0, rosy: 0, slim: 0, bigEyes: 0,
                                    lipstick: 0, lipColor: .rose, blush: 0, sharpen: 0, bokeh: 0,
                                    eyeBright: 0, teeth: 0, night: 0, sticker: .none, filter: .none, filterIntensity: 0.8)

    subscript(feature: BeautyFeature) -> Double {
        get {
            switch feature {
            case .smoothing: return smoothing
            case .whitening: return whitening
            case .rosy: return rosy
            case .slim: return slim
            case .bigEyes: return bigEyes
            case .lipstick: return lipstick
            case .blush: return blush
            case .sharpen: return sharpen
            case .bokeh: return bokeh
            case .eyeBright: return eyeBright
            case .teeth: return teeth
            case .night: return night
            }
        }
        set {
            switch feature {
            case .smoothing: smoothing = newValue
            case .whitening: whitening = newValue
            case .rosy: rosy = newValue
            case .slim: slim = newValue
            case .bigEyes: bigEyes = newValue
            case .lipstick: lipstick = newValue
            case .blush: blush = newValue
            case .sharpen: sharpen = newValue
            case .bokeh: bokeh = newValue
            case .eyeBright: eyeBright = newValue
            case .teeth: teeth = newValue
            case .night: night = newValue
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

// Giải mã chịu lỗi: bản lưu cũ thiếu khoá mới vẫn đọc được (khoá thiếu lấy giá trị mặc định).
extension BeautySettings {
    private enum CodingKeys: String, CodingKey {
        case smoothing, whitening, rosy, slim, bigEyes, lipstick, lipColor, blush, sharpen, bokeh, eyeBright, teeth, night, sticker, filter, filterIntensity
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = BeautySettings.default
        self.init(
            smoothing: try c.decodeIfPresent(Double.self, forKey: .smoothing) ?? d.smoothing,
            whitening: try c.decodeIfPresent(Double.self, forKey: .whitening) ?? d.whitening,
            rosy: try c.decodeIfPresent(Double.self, forKey: .rosy) ?? d.rosy,
            slim: try c.decodeIfPresent(Double.self, forKey: .slim) ?? d.slim,
            bigEyes: try c.decodeIfPresent(Double.self, forKey: .bigEyes) ?? d.bigEyes,
            lipstick: try c.decodeIfPresent(Double.self, forKey: .lipstick) ?? d.lipstick,
            lipColor: (try? c.decodeIfPresent(LipColor.self, forKey: .lipColor)) ?? d.lipColor,
            blush: try c.decodeIfPresent(Double.self, forKey: .blush) ?? d.blush,
            sharpen: try c.decodeIfPresent(Double.self, forKey: .sharpen) ?? d.sharpen,
            bokeh: try c.decodeIfPresent(Double.self, forKey: .bokeh) ?? d.bokeh,
            eyeBright: try c.decodeIfPresent(Double.self, forKey: .eyeBright) ?? d.eyeBright,
            teeth: try c.decodeIfPresent(Double.self, forKey: .teeth) ?? d.teeth,
            night: try c.decodeIfPresent(Double.self, forKey: .night) ?? d.night,
            sticker: (try? c.decodeIfPresent(StickerKind.self, forKey: .sticker)) ?? d.sticker,
            filter: (try? c.decodeIfPresent(FilterPreset.self, forKey: .filter)) ?? d.filter,
            filterIntensity: try c.decodeIfPresent(Double.self, forKey: .filterIntensity) ?? d.filterIntensity
        )
    }
}

/// Màu son.
enum LipColor: String, CaseIterable, Identifiable, Codable {
    case rose, coral, red, berry, nude

    var id: String { rawValue }

    var title: String {
        switch self {
        case .rose: return "Hồng"
        case .coral: return "San hô"
        case .red: return "Đỏ"
        case .berry: return "Mận"
        case .nude: return "Nude"
        }
    }

    /// RGB 0...1
    var rgb: (r: Double, g: Double, b: Double) {
        switch self {
        case .rose: return (0.93, 0.36, 0.52)
        case .coral: return (0.98, 0.45, 0.35)
        case .red: return (0.85, 0.08, 0.15)
        case .berry: return (0.55, 0.10, 0.30)
        case .nude: return (0.80, 0.52, 0.45)
        }
    }
}

extension BeautySettings {
    /// Giảm hiệu ứng nặng khi máy nóng: tắt biến dạng mặt + trang điểm, giảm mịn da.
    func throttled(for state: ProcessInfo.ThermalState) -> BeautySettings {
        switch state {
        case .serious:
            var s = self
            s.slim = 0; s.bigEyes = 0
            return s
        case .critical:
            var s = self
            s.slim = 0; s.bigEyes = 0; s.lipstick = 0; s.blush = 0; s.sharpen = 0; s.bokeh = 0
            s.eyeBright = 0; s.teeth = 0
            s.smoothing = min(s.smoothing, 0.3)
            return s
        default:
            return self
        }
    }
}
