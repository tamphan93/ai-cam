import CoreGraphics

/// Tỉ lệ khung hình (dọc).
enum AspectRatio: String, CaseIterable, Identifiable, Codable {
    case full = "9:16"
    case threeFour = "3:4"
    case square = "1:1"

    var id: String { rawValue }

    /// width / height; nil = giữ nguyên khung gốc.
    var ratio: CGFloat? {
        switch self {
        case .full: return nil
        case .threeFour: return 3.0 / 4.0
        case .square: return 1
        }
    }

    var next: AspectRatio {
        let all = Self.allCases
        return all[(all.firstIndex(of: self)! + 1) % all.count]
    }

    /// Vùng cắt chính giữa trong `extent` (toạ độ Core Image), số nguyên pixel chẵn để encoder dễ chịu.
    func cropRect(for extent: CGRect) -> CGRect {
        guard let ratio else { return extent }
        var w = extent.width, h = extent.height
        if w / h > ratio { w = h * ratio } else { h = w / ratio }
        w = (w / 2).rounded(.down) * 2
        h = (h / 2).rounded(.down) * 2
        return CGRect(x: (extent.midX - w / 2).rounded(.down),
                      y: (extent.midY - h / 2).rounded(.down),
                      width: w, height: h)
    }
}

enum SelfTimer: Int, CaseIterable, Codable {
    case off = 0, three = 3, ten = 10

    var next: SelfTimer {
        let all = Self.allCases
        return all[(all.firstIndex(of: self)! + 1) % all.count]
    }

    var icon: String { self == .off ? "timer" : "timer.circle.fill" }
    var label: String { self == .off ? "Tắt" : "\(rawValue)s" }
}

/// Toán hình học giữa view xem trước, ảnh và cảm biến camera. Gốc toạ độ trên-trái.
enum PreviewGeometry {
    /// Hình chữ nhật ảnh hiển thị trong view (aspect fill hoặc fit).
    static func displayRect(imageSize: CGSize, viewSize: CGSize, fill: Bool) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0 else { return .zero }
        let sx = viewSize.width / imageSize.width, sy = viewSize.height / imageSize.height
        let s = fill ? max(sx, sy) : min(sx, sy)
        let w = imageSize.width * s, h = imageSize.height * s
        return CGRect(x: (viewSize.width - w) / 2, y: (viewSize.height - h) / 2, width: w, height: h)
    }

    /// Điểm chạm → toạ độ chuẩn hoá (0...1) trong ảnh hiển thị. nil nếu chạm ngoài ảnh.
    static func normalizedPoint(_ p: CGPoint, imageSize: CGSize, viewSize: CGSize, fill: Bool) -> CGPoint? {
        let r = displayRect(imageSize: imageSize, viewSize: viewSize, fill: fill)
        guard r.width > 0, r.height > 0, r.contains(p) else { return nil }
        return CGPoint(x: (p.x - r.minX) / r.width, y: (p.y - r.minY) / r.height)
    }

    /// Điểm chuẩn hoá trong vùng cắt → chuẩn hoá trong cả khung gốc.
    /// `crop` và `full` theo toạ độ Core Image (gốc dưới-trái).
    static func toFullFrame(_ p: CGPoint, crop: CGRect, full: CGRect) -> CGPoint {
        guard full.width > 0, full.height > 0 else { return p }
        let x = (crop.minX - full.minX + p.x * crop.width) / full.width
        let yTop = (full.maxY - crop.maxY + p.y * crop.height) / full.height
        return CGPoint(x: x, y: yTop)
    }

    /// Điểm trong khung dọc (đã xoay 90°, có thể lật gương) → point of interest của cảm biến
    /// (hệ toạ độ ngang, (0,0) trên-trái khi nút home bên phải).
    static func devicePoint(fromPortrait p: CGPoint, mirrored: Bool) -> CGPoint {
        mirrored ? CGPoint(x: p.y, y: p.x) : CGPoint(x: p.y, y: 1 - p.x)
    }
}

/// Chế độ đèn flash. Camera sau: flash thật; camera trước: màn hình trắng (chỉ khi Bật).
enum FlashMode: String, CaseIterable, Codable {
    case off, auto, on

    var next: FlashMode {
        let all = Self.allCases
        return all[(all.firstIndex(of: self)! + 1) % all.count]
    }

    var icon: String {
        switch self {
        case .off: return "bolt.slash.fill"
        case .auto: return "bolt.badge.automatic.fill"
        case .on: return "bolt.fill"
        }
    }

    var label: String {
        switch self {
        case .off: return "Tắt flash"
        case .auto: return "Flash tự động"
        case .on: return "Bật flash"
        }
    }

    /// Camera trước dùng màn hình làm đèn khi Bật.
    func usesScreenFlash(front: Bool) -> Bool { front && self == .on }

    /// Bật đèn pin khi quay video bằng camera sau.
    func usesTorchForVideo(front: Bool) -> Bool { !front && self == .on }
}
