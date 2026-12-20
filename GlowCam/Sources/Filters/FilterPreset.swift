import CoreImage
import SwiftUI

/// Bộ lọc màu (filter) kiểu app camera làm đẹp.
enum FilterPreset: String, CaseIterable, Identifiable, Codable {
    case none, natural, pink, fresh, warm, cool, vintage, fade, mono

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: return "Gốc"
        case .natural: return "Tự nhiên"
        case .pink: return "Hồng"
        case .fresh: return "Trong trẻo"
        case .warm: return "Ấm"
        case .cool: return "Lạnh"
        case .vintage: return "Hoài cổ"
        case .fade: return "Phai"
        case .mono: return "Đen trắng"
        }
    }

    /// Màu mẫu hiển thị trên nút chọn filter.
    var swatch: [Color] {
        switch self {
        case .none: return [.gray, .white]
        case .natural: return [Color(red: 0.98, green: 0.82, blue: 0.70), Color(red: 0.95, green: 0.65, blue: 0.55)]
        case .pink: return [Color(red: 1.0, green: 0.75, blue: 0.85), Color(red: 1.0, green: 0.5, blue: 0.7)]
        case .fresh: return [Color(red: 0.75, green: 0.95, blue: 1.0), Color(red: 0.5, green: 0.85, blue: 0.9)]
        case .warm: return [Color(red: 1.0, green: 0.85, blue: 0.55), Color(red: 1.0, green: 0.6, blue: 0.35)]
        case .cool: return [Color(red: 0.7, green: 0.8, blue: 1.0), Color(red: 0.4, green: 0.55, blue: 0.95)]
        case .vintage: return [Color(red: 0.85, green: 0.75, blue: 0.55), Color(red: 0.6, green: 0.45, blue: 0.3)]
        case .fade: return [Color(red: 0.85, green: 0.85, blue: 0.8), Color(red: 0.65, green: 0.65, blue: 0.7)]
        case .mono: return [.white, .black]
        }
    }

    /// Áp filter đầy đủ (100%). Trộn theo cường độ ở `apply(to:intensity:)`.
    private func fullStrength(_ image: CIImage) -> CIImage {
        switch self {
        case .none:
            return image
        case .natural:
            return image
                .applyingFilter("CIVibrance", parameters: ["inputAmount": 0.35])
                .applyingFilter("CIColorControls", parameters: [kCIInputBrightnessKey: 0.02,
                                                                 kCIInputContrastKey: 1.03,
                                                                 kCIInputSaturationKey: 1.0])
        case .pink:
            return image.colorMatrix(r: 1.06, g: 0.97, b: 1.02, bias: (0.03, 0.0, 0.02))
                .applyingFilter("CIColorControls", parameters: [kCIInputBrightnessKey: 0.02,
                                                                 kCIInputContrastKey: 1.0,
                                                                 kCIInputSaturationKey: 1.05])
        case .fresh:
            return image.colorMatrix(r: 0.97, g: 1.01, b: 1.05, bias: (0.0, 0.01, 0.02))
                .applyingFilter("CIColorControls", parameters: [kCIInputBrightnessKey: 0.03,
                                                                 kCIInputContrastKey: 1.05,
                                                                 kCIInputSaturationKey: 1.12])
        case .warm:
            return image.colorMatrix(r: 1.07, g: 1.01, b: 0.90, bias: (0.01, 0.0, 0.0))
        case .cool:
            return image.colorMatrix(r: 0.93, g: 1.0, b: 1.08, bias: (0.0, 0.0, 0.01))
        case .vintage:
            return image.applyingFilter("CIPhotoEffectInstant")
        case .fade:
            return image.applyingFilter("CIPhotoEffectFade")
        case .mono:
            return image.applyingFilter("CIPhotoEffectMono")
        }
    }

    func apply(to image: CIImage, intensity: Double) -> CIImage {
        guard self != .none, intensity > 0.01 else { return image }
        let filtered = fullStrength(image)
        if intensity >= 0.99 { return filtered }
        return image.applyingFilter("CIDissolveTransition", parameters: [
            kCIInputTargetImageKey: filtered,
            kCIInputTimeKey: intensity,
        ])
    }
}

extension CIImage {
    /// Nhân từng kênh màu + cộng bias (0...1).
    func colorMatrix(r: CGFloat, g: CGFloat, b: CGFloat,
                     bias: (CGFloat, CGFloat, CGFloat) = (0, 0, 0)) -> CIImage {
        applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: r, y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: 0, y: g, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: b, w: 0),
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
            "inputBiasVector": CIVector(x: bias.0, y: bias.1, z: bias.2, w: 0),
        ])
    }
}
