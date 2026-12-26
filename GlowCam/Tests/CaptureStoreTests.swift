import XCTest
@testable import GlowCam

@MainActor
final class CaptureStoreTests: XCTestCase {
    private var dir: URL!

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("captures-\(UUID().uuidString)")
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: dir)
    }

    func testKindFromExtension() {
        XCTAssertEqual(CaptureItem.kind(for: URL(fileURLWithPath: "/a/b.JPG")), .photo)
        XCTAssertEqual(CaptureItem.kind(for: URL(fileURLWithPath: "/a/b.mov")), .video)
        XCTAssertNil(CaptureItem.kind(for: URL(fileURLWithPath: "/a/b.txt")))
    }

    func testFileNameFormat() {
        let d = Date(timeIntervalSince1970: 0)
        let name = CaptureStore.fileName(kind: .photo, date: d)
        XCTAssertTrue(name.hasPrefix("IMG-"))
        XCTAssertTrue(name.hasSuffix(".jpg"))
        XCTAssertTrue(CaptureStore.fileName(kind: .video, date: d).hasSuffix(".mov"))
    }

    func testAddReloadDelete() throws {
        let store = CaptureStore(directory: dir)
        XCTAssertTrue(store.items.isEmpty)
        try store.addPhoto(data: Data([0xFF, 0xD8, 0xFF]))
        let src = FileManager.default.temporaryDirectory.appendingPathComponent("src-\(UUID().uuidString).mov")
        try Data([0, 1, 2]).write(to: src)
        let video = try store.addVideo(from: src)
        XCTAssertEqual(store.items.count, 2)
        XCTAssertEqual(store.items.first, video)         // mới nhất trước

        let reloaded = CaptureStore(directory: dir)
        XCTAssertEqual(reloaded.items.count, 2)
        XCTAssertGreaterThan(reloaded.totalBytes, 0)

        reloaded.delete([video])
        XCTAssertEqual(reloaded.items.count, 1)
        XCTAssertFalse(FileManager.default.fileExists(atPath: video.url.path))
        reloaded.deleteAll()
        XCTAssertTrue(reloaded.items.isEmpty)
        try? FileManager.default.removeItem(at: src)
    }
}
