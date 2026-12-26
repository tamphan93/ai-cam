import AVFoundation
import XCTest
@testable import GlowCam

final class VideoTrimmerTests: XCTestCase {
    func testTimeRangeClamps() {
        let r = VideoTrimmer.timeRange(start: -2, end: 50, duration: 10)
        XCTAssertEqual(r.start.seconds, 0, accuracy: 0.01)
        XCTAssertEqual(r.end.seconds, 10, accuracy: 0.01)
    }

    func testOutputDuration() {
        let r = VideoTrimmer.timeRange(start: 1, end: 3, duration: 10)
        XCTAssertEqual(VideoTrimmer.outputDuration(r, speed: 0.5), 4, accuracy: 0.01)
        XCTAssertEqual(VideoTrimmer.outputDuration(r, speed: 2), 1, accuracy: 0.01)
        XCTAssertTrue(VideoTrimmer.speeds.contains(1))
    }

    func testTimeRangeEnforcesMinimumLength() {
        let r = VideoTrimmer.timeRange(start: 5, end: 5, duration: 10)
        XCTAssertEqual(r.duration.seconds, 0.3, accuracy: 0.01)
        let tail = VideoTrimmer.timeRange(start: 9.99, end: 10, duration: 10)
        XCTAssertLessThanOrEqual(tail.end.seconds, 10.0001)
        XCTAssertGreaterThanOrEqual(tail.duration.seconds, 0.29)
    }
}
