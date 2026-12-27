import AVFoundation
import Foundation
import ImageIO

/// Sắp xếp thư viện (thuần – có test).
enum GallerySort: String, CaseIterable {
    case newest = "Mới nhất", oldest = "Cũ nhất", largest = "Dung lượng lớn"

    func sorted(_ items: [CaptureItem], size: (CaptureItem) -> Int64) -> [CaptureItem] {
        switch self {
        case .newest: return items.sorted { $0.date > $1.date }
        case .oldest: return items.sorted { $0.date < $1.date }
        case .largest:
            let sizes = Dictionary(uniqueKeysWithValues: items.map { ($0.id, size($0)) })
            return items.sorted { (sizes[$0.id] ?? 0) > (sizes[$1.id] ?? 0) }
        }
    }
}

/// Thông tin file ảnh / video.
struct MediaInfo: Equatable {
    var pixelSize: CGSize?
    var bytes: Int64
    var duration: Double?

    static func fileSize(_ url: URL) -> Int64 {
        Int64((try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
    }

    static func load(_ item: CaptureItem) async -> MediaInfo {
        var info = MediaInfo(pixelSize: nil, bytes: fileSize(item.url), duration: nil)
        switch item.kind {
        case .photo:
            if let src = CGImageSourceCreateWithURL(item.url as CFURL, nil),
               let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
               let w = props[kCGImagePropertyPixelWidth] as? Int,
               let h = props[kCGImagePropertyPixelHeight] as? Int {
                info.pixelSize = CGSize(width: w, height: h)
            }
        case .video:
            let asset = AVURLAsset(url: item.url)
            info.duration = try? await asset.load(.duration).seconds
            if let track = try? await asset.loadTracks(withMediaType: .video).first,
               let size = try? await track.load(.naturalSize),
               let t = try? await track.load(.preferredTransform) {
                let r = CGRect(origin: .zero, size: size).applying(t)
                info.pixelSize = CGSize(width: abs(r.width), height: abs(r.height))
            }
        }
        return info
    }

    /// "1080 × 1920 · 2,1 MP"
    static func resolutionText(_ size: CGSize?) -> String {
        guard let size else { return "—" }
        let mp = size.width * size.height / 1_000_000
        return "\(Int(size.width)) × \(Int(size.height)) · \(String(format: "%.1f", mp)) MP"
    }
}
