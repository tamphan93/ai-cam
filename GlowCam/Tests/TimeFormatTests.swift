import XCTest
@testable import GlowCam

final class TimeFormatTests: XCTestCase {
    func testPrecise() {
        XCTAssertEqual(TimeFormat.precise(0), "00:00.00")
        XCTAssertEqual(TimeFormat.precise(75.25), "01:15.25")
        XCTAssertEqual(TimeFormat.precise(.nan), "00:00.00")
        XCTAssertEqual(TimeFormat.precise(-3), "00:00.00")
    }

    func testShort() {
        XCTAssertEqual(TimeFormat.short(75.9), "01:15")
        XCTAssertEqual(TimeFormat.short(.infinity), "00:00")
    }
}
