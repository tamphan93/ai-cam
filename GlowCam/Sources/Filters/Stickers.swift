import CoreImage
import UIKit

/// Sticker gắn theo khuôn mặt (vẽ bằng emoji, không cần tài nguyên ảnh).
enum StickerKind: String, CaseIterable, Identifiable, Codable {
    case none, crown, glasses, hearts, flowers, sparkles

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: return "Không"
        case .crown: return "Vương miện"
        case .glasses: return "Kính"
        case .hearts: return "Tim"
        case .flowers: return "Hoa"
        case .sparkles: return "Lấp lánh"
        }
    }

    var preview: String {
        switch self {
        case .none: return "🚫"
        case .crown: return "👑"
        case .glasses: return "🕶️"
        case .hearts: return "💕"
        case .flowers: return "🌸"
        case .sparkles: return "✨"
        }
    }
}

struct StickerPlacement: Equatable {
    let emoji: String
    let center: CGPoint
    let width: CGFloat
    let angle: CGFloat     // radian, theo độ nghiêng đầu
}

/// Vị trí sticker theo khuôn mặt (toạ độ Core Image, gốc dưới-trái). Thuần – có test.
enum StickerLayout {
    /// Góc nghiêng đầu từ 2 mắt (0 nếu thiếu).
    static func roll(_ face: FaceGeometry) -> CGFloat {
        guard let a = face.leftEye, let b = face.rightEye else { return 0 }
        let (l, r) = a.x <= b.x ? (a, b) : (b, a)
        return atan2(r.y - l.y, r.x - l.x)
    }

    static func placements(_ kind: StickerKind, face: FaceGeometry) -> [StickerPlacement] {
        let b = face.bounds, w = b.width, h = b.height
        let angle = roll(face)
        // Đẩy một điểm theo hướng "lên trên đầu" đã xoay theo góc nghiêng
        func up(_ p: CGPoint, _ d: CGFloat) -> CGPoint {
            CGPoint(x: p.x - sin(angle) * d, y: p.y + cos(angle) * d)
        }
        let top = up(CGPoint(x: b.midX, y: b.midY), h * 0.5)

        switch kind {
        case .none:
            return []
        case .crown:
            return [StickerPlacement(emoji: "👑", center: up(top, h * 0.18), width: w * 0.75, angle: angle)]
        case .glasses:
            guard let l = face.leftEye, let r = face.rightEye else { return [] }
            let mid = CGPoint(x: (l.x + r.x) / 2, y: (l.y + r.y) / 2)
            let dist = hypot(r.x - l.x, r.y - l.y)
            return [StickerPlacement(emoji: "🕶️", center: mid, width: dist * 2.3, angle: angle)]
        case .hearts:
            return BeautyFilterEngine.cheekCenters(face).map {
                StickerPlacement(emoji: "💗", center: $0, width: w * 0.22, angle: angle)
            }
        case .flowers:
            let side = w * 0.38
            let l = CGPoint(x: top.x - cos(angle) * side, y: top.y - sin(angle) * side)
            let r = CGPoint(x: top.x + cos(angle) * side, y: top.y + sin(angle) * side)
            return [StickerPlacement(emoji: "🌸", center: l, width: w * 0.32, angle: angle - 0.3),
                    StickerPlacement(emoji: "🌸", center: r, width: w * 0.32, angle: angle + 0.3)]
        case .sparkles:
            return [StickerPlacement(emoji: "✨", center: up(CGPoint(x: b.minX, y: b.midY), h * 0.45), width: w * 0.3, angle: 0),
                    StickerPlacement(emoji: "✨", center: up(CGPoint(x: b.maxX, y: b.midY), h * 0.35), width: w * 0.22, angle: 0),
                    StickerPlacement(emoji: "⭐️", center: up(top, h * 0.12), width: w * 0.18, angle: 0)]
        }
    }
}

/// Vẽ emoji thành CIImage (cache) và ghép lên ảnh.
final class StickerRenderer: @unchecked Sendable {
    static let shared = StickerRenderer()
    static let tile: CGFloat = 256

    private let lock = NSLock()
    private var cache: [String: CIImage] = [:]

    func image(for emoji: String) -> CIImage? {
        lock.lock(); defer { lock.unlock() }
        if let hit = cache[emoji] { return hit }
        let size = CGSize(width: Self.tile, height: Self.tile)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let img = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            let style = NSMutableParagraphStyle()
            style.alignment = .center
            let attrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: Self.tile * 0.78),
                                                        .paragraphStyle: style]
            let text = emoji as NSString
            let textSize = text.size(withAttributes: attrs)
            text.draw(in: CGRect(x: 0, y: (size.height - textSize.height) / 2,
                                 width: size.width, height: textSize.height), withAttributes: attrs)
        }
        guard let cg = img.cgImage else { return nil }
        let ci = CIImage(cgImage: cg)
        cache[emoji] = ci
        return ci
    }

    func overlay(_ kind: StickerKind, faces: [FaceGeometry], on image: CIImage) -> CIImage {
        guard kind != .none, !faces.isEmpty else { return image }
        var out = image
        for face in faces {
            for p in StickerLayout.placements(kind, face: face) {
                guard let sticker = self.image(for: p.emoji) else { continue }
                let half = Self.tile / 2
                let s = p.width / Self.tile
                let t = CGAffineTransform(translationX: -half, y: -half)
                    .concatenating(CGAffineTransform(scaleX: s, y: s))
                    .concatenating(CGAffineTransform(rotationAngle: p.angle))
                    .concatenating(CGAffineTransform(translationX: p.center.x, y: p.center.y))
                out = sticker.transformed(by: t).composited(over: out)
            }
        }
        return out.cropped(to: image.extent)
    }
}
