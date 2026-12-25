import XCTest
@testable import GlowCam

final class CollageLayoutTests: XCTestCase {
    func testCapacity() {
        XCTAssertEqual(CollageLayout.two.capacity, 2)
        XCTAssertEqual(CollageLayout.strip4.capacity, 4)
        XCTAssertEqual(CollageLayout.grid6.capacity, 6)
        XCTAssertEqual(CollageLayout.grid9.capacity, 9)
    }

    func testAvailableLayouts() {
        XCTAssertEqual(CollageLayout.available(for: 1), [])
        XCTAssertEqual(Set(CollageLayout.available(for: 2)), [.two, .twoSide])
        XCTAssertTrue(CollageLayout.available(for: 9).contains(.grid9))
        XCTAssertFalse(CollageLayout.available(for: 8).contains(.grid9))
    }

    func testCanvasAndCellsForGrid4() {
        let l = CollageLayout.grid4
        let size = l.canvasSize(cellAspect: 0.5, cellWidth: 100, spacing: 10)
        XCTAssertEqual(size, CGSize(width: 230, height: 430))
        let rects = l.cellRects(cellAspect: 0.5, cellWidth: 100, spacing: 10)
        XCTAssertEqual(rects.count, 4)
        XCTAssertEqual(rects[0], CGRect(x: 10, y: 10, width: 100, height: 200))
        XCTAssertEqual(rects[3], CGRect(x: 120, y: 220, width: 100, height: 200))
        // Mọi ô nằm trong canvas
        XCTAssertTrue(rects.allSatisfy { CGRect(origin: .zero, size: size).contains($0) })
    }

    func testAspectFillCrop() {
        // Ảnh dọc 1080x1920 vào ô vuông → cắt giữa theo chiều cao
        let crop = CollageLayout.aspectFillCrop(imageSize: CGSize(width: 1080, height: 1920), cellAspect: 1)
        XCTAssertEqual(crop, CGRect(x: 0, y: 420, width: 1080, height: 1080))
        // Ảnh ngang vào ô dọc → cắt giữa theo chiều rộng
        let crop2 = CollageLayout.aspectFillCrop(imageSize: CGSize(width: 2000, height: 1000), cellAspect: 0.5)
        XCTAssertEqual(crop2, CGRect(x: 750, y: 0, width: 500, height: 1000))
    }

    func testBurstTimesClampToEnd() {
        let t = FrameRanking.burstTimes(start: 9.9, count: 5, frameRate: 10, stride: 1, duration: 10)
        XCTAssertEqual(t.count, 5)
        XCTAssertTrue(t.allSatisfy { $0 <= 10 })
        XCTAssertEqual(t[1] - t[0], 0.1, accuracy: 1e-9)
        let fromStart = FrameRanking.burstTimes(start: 0, count: 3, frameRate: 30, stride: 3, duration: 10)
        assertClose(fromStart, [0, 0.1, 0.2])
    }
}

private func assertClose(_ a: [Double], _ b: [Double], accuracy: Double = 1e-9, file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertEqual(a.count, b.count, file: file, line: line)
    for (x, y) in zip(a, b) { XCTAssertEqual(x, y, accuracy: accuracy, file: file, line: line) }
}
