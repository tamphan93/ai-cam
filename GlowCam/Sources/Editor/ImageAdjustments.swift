import CoreImage

/// Cắt khung trong trình sửa ảnh.
enum EditorCrop: String, CaseIterable, Identifiable, Codable {
    case original = "Gốc", square = "1:1", threeFour = "3:4", fourFive = "4:5", nineSixteen = "9:16", sixteenNine = "16:9"
    var id: String { rawValue }

    /// width / height
    var ratio: CGFloat? {
        switch self {
        case .original: return nil
        case .square: return 1
        case .threeFour: return 3.0 / 4.0
        case .fourFive: return 4.0 / 5.0
        case .nineSixteen: return 9.0 / 16.0
        case .sixteenNine: return 16.0 / 9.0
        }
    }
}

/// Chỉnh màu + cắt/xoay cho ảnh tĩnh. Giá trị màu -1...1 (0 = không đổi).
struct ImageAdjustments: Equatable, Codable {
    var brightness: Double = 0
    var contrast: Double = 0
    var saturation: Double = 0
    var warmth: Double = 0
    var vignette: Double = 0          // 0...1
    var quarterTurns: Int = 0         // số lần xoay 90° theo chiều kim đồng hồ
    var crop: EditorCrop = .original

    var isIdentity: Bool { self == ImageAdjustments() }

    enum Param: String, CaseIterable, Identifiable {
        case brightness = "Độ sáng", contrast = "Tương phản", saturation = "Bão hoà", warmth = "Nhiệt độ", vignette = "Viền tối"
        var id: String { rawValue }
        var icon: String {
            switch self {
            case .brightness: return "sun.max"
            case .contrast: return "circle.lefthalf.filled"
            case .saturation: return "drop.halffull"
            case .warmth: return "thermometer.medium"
            case .vignette: return "circle.dashed"
            }
        }
        var range: ClosedRange<Double> { self == .vignette ? 0...1 : -1...1 }
    }

    subscript(p: Param) -> Double {
        get {
            switch p {
            case .brightness: return brightness
            case .contrast: return contrast
            case .saturation: return saturation
            case .warmth: return warmth
            case .vignette: return vignette
            }
        }
        set {
            switch p {
            case .brightness: brightness = newValue
            case .contrast: contrast = newValue
            case .saturation: saturation = newValue
            case .warmth: warmth = newValue
            case .vignette: vignette = newValue
            }
        }
    }

    mutating func rotate(clockwise: Bool) {
        quarterTurns = ((quarterTurns + (clockwise ? 1 : -1)) % 4 + 4) % 4
    }

    /// Áp chỉnh màu → xoay → cắt. Kết quả có extent bắt đầu tại (0,0).
    func apply(to input: CIImage) -> CIImage {
        var image = input
        if brightness != 0 || contrast != 0 || saturation != 0 {
            image = image.applyingFilter("CIColorControls", parameters: [
                kCIInputBrightnessKey: brightness * 0.25,
                kCIInputContrastKey: 1 + contrast * 0.35,
                kCIInputSaturationKey: 1 + saturation,
            ])
        }
        if warmth != 0 {
            let w = CGFloat(warmth)
            image = image.colorMatrix(r: 1 + 0.08 * w, g: 1 + 0.01 * w, b: 1 - 0.1 * w)
        }
        if vignette > 0 {
            let e = input.extent
            image = image.applyingFilter("CIVignetteEffect", parameters: [
                kCIInputCenterKey: CIVector(x: e.midX, y: e.midY),
                kCIInputRadiusKey: max(e.width, e.height) * 0.6,
                kCIInputIntensityKey: vignette * 0.9,
                "inputFalloff": 0.6,
            ])
        }
        image = image.cropped(to: input.extent)

        let orientations: [CGImagePropertyOrientation] = [.up, .right, .down, .left]
        let turned = image.oriented(orientations[((quarterTurns % 4) + 4) % 4])
        image = turned.transformed(by: CGAffineTransform(translationX: -turned.extent.minX, y: -turned.extent.minY))

        if let ratio = crop.ratio {
            let rect = CropMath.centered(in: image.extent, ratio: ratio)
            image = image.cropped(to: rect)
                .transformed(by: CGAffineTransform(translationX: -rect.minX, y: -rect.minY))
        }
        return image
    }
}

enum CropMath {
    /// Vùng cắt chính giữa có tỉ lệ `ratio` (w/h), số pixel chẵn.
    static func centered(in extent: CGRect, ratio: CGFloat) -> CGRect {
        var w = extent.width, h = extent.height
        if w / h > ratio { w = h * ratio } else { h = w / ratio }
        w = (w / 2).rounded(.down) * 2
        h = (h / 2).rounded(.down) * 2
        return CGRect(x: (extent.midX - w / 2).rounded(.down),
                      y: (extent.midY - h / 2).rounded(.down),
                      width: w, height: h)
    }
}
