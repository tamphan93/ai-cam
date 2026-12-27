import UIKit
import XCTest
@testable import GlowCam

final class MediaInfoTests: XCTestCase {
    private func item(_ name: String, _ t: TimeInterval) -> CaptureItem {
        CaptureItem(url: URL(fileURLWithPath: "/tmp/\(name).jpg"), kind: .photo, date: Date(timeIntervalSince1970: t))
    }

    func testSort() {
        let a = item("a", 1), b = item("b", 3), c = item("c", 2)
        let sizes: [String: Int64] = ["a": 500, "b": 10, "c": 99]
        let size: (CaptureItem) -> Int64 = { sizes[$0.url.deletingPathExtension().lastPathComponent] ?? 0 }
        XCTAssertEqual(GallerySort.newest.sorted([a, b, c], size: size).map(\.date.timeIntervalSince1970), [3, 2, 1])
        XCTAssertEqual(GallerySort.oldest.sorted([a, b, c], size: size).map(\.date.timeIntervalSince1970), [1, 2, 3])
        XCTAssertEqual(GallerySort.largest.sorted([a, b, c], size: size).map(\.date.timeIntervalSince1970), [1, 2, 3])
    }

    func testResolutionText() {
        XCTAssertEqual(MediaInfo.resolutionText(nil), "—")
        XCTAssertEqual(MediaInfo.resolutionText(CGSize(width: 1080, height: 1920)), "1080 × 1920 · 2.1 MP")
    }

    func testLoadPhotoInfo() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("info-\(UUID()).jpg")
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let img = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 30), format: format).image { ctx in
            UIColor.red.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: 40, height: 30))
        }
        try XCTUnwrap(img.jpegData(compressionQuality: 0.9)).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let info = await MediaInfo.load(CaptureItem(url: url, kind: .photo, date: Date()))
        XCTAssertEqual(info.pixelSize, CGSize(width: 40, height: 30))
        XCTAssertGreaterThan(info.bytes, 0)
    }
}
