import CoreMedia
import XCTest
@testable import GlowCam

final class PauseTimelineTests: XCTestCase {
    private func t(_ frame: Int) -> CMTime { CMTime(value: CMTimeValue(frame), timescale: 30) }

    func testNoPausePassesThrough() {
        var tl = PauseTimeline(fps: 30)
        XCTAssertEqual(tl.videoTime(t(0)), t(0))
        XCTAssertEqual(tl.videoTime(t(1)), t(1))
        XCTAssertEqual(tl.audioTime(t(1)), t(1))
    }

    func testPauseDropsAndResumeIsContiguous() {
        var tl = PauseTimeline(fps: 30)
        _ = tl.videoTime(t(0)); _ = tl.videoTime(t(1))
        tl.pause()
        XCTAssertNil(tl.videoTime(t(2)))
        XCTAssertNil(tl.audioTime(t(2)))
        tl.resume()
        XCTAssertNil(tl.audioTime(t(50)))            // chờ khung hình đầu tiên sau khi tiếp tục
        XCTAssertEqual(tl.videoTime(t(60)), t(2))    // nối liền ngay sau khung 1
        XCTAssertEqual(tl.videoTime(t(61)), t(3))
        XCTAssertEqual(tl.audioTime(t(61)), t(3))
    }

    func testTwoPausesAccumulate() {
        var tl = PauseTimeline(fps: 30)
        _ = tl.videoTime(t(0))
        tl.pause(); tl.resume()
        XCTAssertEqual(tl.videoTime(t(10)), t(1))
        tl.pause(); tl.resume()
        XCTAssertEqual(tl.videoTime(t(100)), t(2))
        XCTAssertEqual(tl.offset, t(98))
    }

    func testResumeWithoutPauseIsNoop() {
        var tl = PauseTimeline(fps: 30)
        _ = tl.videoTime(t(0))
        tl.resume()
        XCTAssertEqual(tl.videoTime(t(5)), t(5))
    }
}
