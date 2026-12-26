import AVFoundation
import Foundation
import ImageIO
import Observation
import UIKit

struct CaptureItem: Identifiable, Hashable {
    enum Kind: String { case photo, video }
    let url: URL
    let kind: Kind
    let date: Date
    var id: URL { url }

    static func kind(for url: URL) -> Kind? {
        switch url.pathExtension.lowercased() {
        case "jpg", "jpeg", "heic", "png": return .photo
        case "mov", "mp4", "m4v": return .video
        default: return nil
        }
    }
}

/// Thư viện trong app: lưu ảnh/video đã chụp trong Documents/Captures.
@MainActor
@Observable
final class CaptureStore {
    static let shared = CaptureStore()

    private(set) var items: [CaptureItem] = []
    let directory: URL

    init(directory: URL? = nil) {
        self.directory = directory ?? FileManager.default
            .urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Captures", isDirectory: true)
        try? FileManager.default.createDirectory(at: self.directory, withIntermediateDirectories: true)
        reload()
    }

    /// Đọc lại thư mục, mới nhất trước.
    func reload() {
        let fm = FileManager.default
        let urls = (try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.creationDateKey])) ?? []
        items = urls.compactMap { url -> CaptureItem? in
            guard let kind = CaptureItem.kind(for: url) else { return nil }
            let date = (try? url.resourceValues(forKeys: [.creationDateKey]))?.creationDate ?? .distantPast
            return CaptureItem(url: url, kind: kind, date: date)
        }
        .sorted { $0.date == $1.date ? $0.url.lastPathComponent > $1.url.lastPathComponent : $0.date > $1.date }
    }

    nonisolated static func fileName(kind: CaptureItem.Kind, date: Date = Date()) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd-HHmmss-SSS"
        return (kind == .photo ? "IMG-" : "VID-") + f.string(from: date) + (kind == .photo ? ".jpg" : ".mov")
    }

    @discardableResult
    func addPhoto(data: Data) throws -> CaptureItem {
        let url = directory.appendingPathComponent(Self.fileName(kind: .photo))
        try data.write(to: url, options: .atomic)
        let item = CaptureItem(url: url, kind: .photo, date: Date())
        items.insert(item, at: 0)
        return item
    }

    /// Sao chép video vào thư viện app; trả về URL mới (bền vững, không bị dọn như file tạm).
    @discardableResult
    func addVideo(from source: URL) throws -> CaptureItem {
        let url = directory.appendingPathComponent(Self.fileName(kind: .video))
        try FileManager.default.copyItem(at: source, to: url)
        let item = CaptureItem(url: url, kind: .video, date: Date())
        items.insert(item, at: 0)
        return item
    }

    func delete(_ item: CaptureItem) {
        try? FileManager.default.removeItem(at: item.url)
        items.removeAll { $0.id == item.id }
        ThumbnailCache.shared.remove(item.url)
    }

    func delete(_ batch: [CaptureItem]) {
        for item in batch { delete(item) }
    }

    func deleteAll() {
        for item in items { try? FileManager.default.removeItem(at: item.url) }
        items.removeAll()
        ThumbnailCache.shared.removeAll()
    }

    var totalBytes: Int64 {
        items.reduce(0) { sum, item in
            sum + Int64((try? item.url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
        }
    }
}

/// Ảnh thu nhỏ cho lưới thư viện (cache trong bộ nhớ).
final class ThumbnailCache: @unchecked Sendable {
    static let shared = ThumbnailCache()
    private let cache = NSCache<NSURL, UIImage>()

    func remove(_ url: URL) { cache.removeObject(forKey: url as NSURL) }
    func removeAll() { cache.removeAllObjects() }

    func thumbnail(for item: CaptureItem, maxPixel: CGFloat = 300) async -> UIImage? {
        if let hit = cache.object(forKey: item.url as NSURL) { return hit }
        let image: UIImage?
        switch item.kind {
        case .photo:
            image = await Task.detached(priority: .utility) {
                guard let src = CGImageSourceCreateWithURL(item.url as CFURL, nil),
                      let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, [
                          kCGImageSourceCreateThumbnailFromImageAlways: true,
                          kCGImageSourceCreateThumbnailWithTransform: true,
                          kCGImageSourceThumbnailMaxPixelSize: maxPixel,
                      ] as CFDictionary) else { return nil }
                return UIImage(cgImage: cg)
            }.value
        case .video:
            let generator = AVAssetImageGenerator(asset: AVURLAsset(url: item.url))
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: maxPixel, height: maxPixel)
            image = (try? await generator.image(at: .zero)).map { UIImage(cgImage: $0.image) }
        }
        if let image { cache.setObject(image, forKey: item.url as NSURL) }
        return image
    }
}
