import Foundation

/// Dọn file video tạm (bản quay / bản nhập từ thư viện) còn sót từ lần chạy trước.
enum TempFiles {
    static let prefixes = ["GlowCam-", "import-"]

    static func cleanup(olderThan age: TimeInterval = 0) {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory
        guard let files = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey]) else { return }
        let cutoff = Date().addingTimeInterval(-age)
        for url in files where prefixes.contains(where: url.lastPathComponent.hasPrefix) {
            let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
            if modified <= cutoff { try? fm.removeItem(at: url) }
        }
    }
}
