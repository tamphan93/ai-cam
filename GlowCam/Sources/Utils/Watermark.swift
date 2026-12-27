import UIKit

/// Hình mờ góc dưới-phải cho ảnh chụp.
enum Watermark {
    enum Mode: Int, CaseIterable {
        case off = 0, date = 1, text = 2

        var title: String {
            switch self {
            case .off: return "Tắt"
            case .date: return "Ngày giờ"
            case .text: return "Chữ tuỳ chọn"
            }
        }
    }

    /// Nội dung hình mờ (nil = không vẽ). Thuần – có test.
    static func content(mode: Mode, custom: String, date: Date, locale: Locale = Locale(identifier: "vi_VN"),
                        timeZone: TimeZone = .current) -> String? {
        switch mode {
        case .off:
            return nil
        case .date:
            let f = DateFormatter()
            f.locale = locale
            f.timeZone = timeZone
            f.dateFormat = "dd/MM/yyyy HH:mm"
            return f.string(from: date)
        case .text:
            let t = custom.trimmingCharacters(in: .whitespacesAndNewlines)
            return t.isEmpty ? nil : String(t.prefix(40))
        }
    }

    /// Cỡ chữ theo cạnh ngắn của ảnh.
    static func fontSize(for size: CGSize) -> CGFloat { max(min(size.width, size.height) * 0.035, 12) }

    static func apply(_ text: String?, to image: UIImage) -> UIImage {
        guard let text else { return image }
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = image.scale
        let size = image.size
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(at: .zero)
            let fs = fontSize(for: size)
            let shadow = NSShadow()
            shadow.shadowColor = UIColor.black.withAlphaComponent(0.45)
            shadow.shadowBlurRadius = fs * 0.2
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: fs, weight: .semibold),
                .foregroundColor: UIColor.white.withAlphaComponent(0.85),
                .shadow: shadow,
            ]
            let str = text as NSString
            let ts = str.size(withAttributes: attrs)
            let margin = fs * 0.9
            str.draw(at: CGPoint(x: size.width - ts.width - margin, y: size.height - ts.height - margin),
                     withAttributes: attrs)
        }
    }
}
