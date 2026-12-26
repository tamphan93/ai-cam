import XCTest
@testable import GlowCam

final class AppPreferencesTests: XCTestCase {
    func testBitrateScalesWithFpsAndCodec() {
        let h264_30 = AppPreferences.bitrate(width: 1080, height: 1920, fps: 30, hevc: false)
        let h264_60 = AppPreferences.bitrate(width: 1080, height: 1920, fps: 60, hevc: false)
        let hevc_30 = AppPreferences.bitrate(width: 1080, height: 1920, fps: 30, hevc: true)
        XCTAssertEqual(h264_60, h264_30 * 2, accuracy: 2)
        XCTAssertLessThan(hevc_30, h264_30)
        XCTAssertTrue((8_000_000...14_000_000).contains(h264_30))
    }

    func testDefaults() {
        AppPreferences.register()
        XCTAssertTrue([30, 60].contains(AppPreferences.videoFPS))
    }
}

final class RecordingLimitTests: XCTestCase {
    func testProgress() {
        XCTAssertNil(RecordingLimit.progress(elapsed: 5, limit: 0))
        XCTAssertEqual(RecordingLimit.progress(elapsed: 7.5, limit: 15)!, 0.5, accuracy: 1e-9)
        XCTAssertEqual(RecordingLimit.progress(elapsed: 99, limit: 15), 1)
    }

    func testShouldStop() {
        XCTAssertFalse(RecordingLimit.shouldStop(elapsed: 1000, limit: 0))
        XCTAssertFalse(RecordingLimit.shouldStop(elapsed: 14.9, limit: 15))
        XCTAssertTrue(RecordingLimit.shouldStop(elapsed: 15, limit: 15))
    }

    func testLabels() {
        XCTAssertEqual(RecordingLimit.label(0), "Không giới hạn")
        XCTAssertEqual(RecordingLimit.label(30), "30 giây")
    }
}
