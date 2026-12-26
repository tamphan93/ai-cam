import XCTest
@testable import GlowCam

final class CompareSplitTests: XCTestCase {
    func testFitRect() {
        let r = CompareSplitView.fitRect(imageSize: CGSize(width: 1000, height: 500), in: CGSize(width: 200, height: 400))
        XCTAssertEqual(r, CGRect(x: 0, y: 150, width: 200, height: 100))
    }

    func testClamp() {
        XCTAssertEqual(CompareSplitView.clampSplit(-1), 0.02)
        XCTAssertEqual(CompareSplitView.clampSplit(0.5), 0.5)
        XCTAssertEqual(CompareSplitView.clampSplit(3), 0.98)
    }

    func testCanCompare() {
        XCTAssertTrue(CompareSplitView.canCompare(CGSize(width: 1080, height: 1920), CGSize(width: 900, height: 1600)))
        XCTAssertFalse(CompareSplitView.canCompare(CGSize(width: 1080, height: 1920), CGSize(width: 1080, height: 1080)))
    }
}
