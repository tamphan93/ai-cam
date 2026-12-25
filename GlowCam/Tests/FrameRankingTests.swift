import XCTest
@testable import GlowCam

final class FrameRankingTests: XCTestCase {
    func testScoresWithoutFacesUseNormalizedSharpness() {
        let s: [FrameRanking.Sample] = [
            .init(time: 0, faceQuality: nil, sharpness: 0.2),
            .init(time: 1, faceQuality: nil, sharpness: 0.4),
        ]
        XCTAssertEqual(FrameRanking.scores(for: s), [0.5, 1.0])
    }

    func testFramesWithoutFaceArePenalizedWhenVideoHasPeople() {
        let s: [FrameRanking.Sample] = [
            .init(time: 0, faceQuality: nil, sharpness: 1.0),   // nét nhưng không thấy mặt
            .init(time: 1, faceQuality: 0.6, sharpness: 0.5),
        ]
        let sc = FrameRanking.scores(for: s)
        XCTAssertEqual(sc[0], 0.25, accuracy: 1e-9)
        XCTAssertEqual(sc[1], 0.7 * 0.6 + 0.3 * 0.5, accuracy: 1e-9)
        XCTAssertGreaterThan(sc[1], sc[0])
    }

    func testSelectRespectsMinGapAndLimit() {
        let s: [FrameRanking.Sample] = [
            .init(time: 0.0, faceQuality: 0.9, sharpness: 1),
            .init(time: 0.1, faceQuality: 0.95, sharpness: 1),  // quá gần khung 0.0
            .init(time: 2.0, faceQuality: 0.5, sharpness: 1),
            .init(time: 4.0, faceQuality: 0.3, sharpness: 1),
        ]
        let picked = FrameRanking.select(s, maxResults: 2, minGap: 1.0)
        XCTAssertEqual(picked.map(\.index), [1, 2])
        XCTAssertTrue(picked.allSatisfy(\.hasFace))
        XCTAssertGreaterThanOrEqual(picked[0].score, picked[1].score)
    }

    func testSelectEmpty() {
        XCTAssertTrue(FrameRanking.select([], maxResults: 5, minGap: 1).isEmpty)
    }

    func testSampleCountBounds() {
        XCTAssertEqual(FrameRanking.sampleCount(duration: 0.5), 8)
        XCTAssertEqual(FrameRanking.sampleCount(duration: 5), 20)
        XCTAssertEqual(FrameRanking.sampleCount(duration: 600), 48)
    }

    func testEvenlySpacedTimes() {
        XCTAssertEqual(FrameRanking.evenlySpacedTimes(duration: 4, count: 4), [0.5, 1.5, 2.5, 3.5])
        XCTAssertTrue(FrameRanking.evenlySpacedTimes(duration: 0, count: 4).isEmpty)
    }
}
