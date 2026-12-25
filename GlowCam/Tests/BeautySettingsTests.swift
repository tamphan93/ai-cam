import XCTest
@testable import GlowCam

final class BeautySettingsTests: XCTestCase {
    func testSubscriptReadsAndWritesEachFeature() {
        var s = BeautySettings.off
        for (i, f) in BeautyFeature.allCases.enumerated() {
            let v = Double(i + 1) / 10
            s[f] = v
            XCTAssertEqual(s[f], v)
        }
        XCTAssertEqual(s.smoothing, 0.1)
        XCTAssertEqual(s.bigEyes, 0.5)
    }

    func testOffHasNoEffects() {
        let off = BeautySettings.off
        XCTAssertTrue(BeautyFeature.allCases.allSatisfy { off[$0] == 0 })
        XCTAssertEqual(off.filter, .none)
    }

    func testCodableRoundTrip() throws {
        var s = BeautySettings.default
        s.filter = .pink
        s.slim = 0.77
        let data = try JSONEncoder().encode(s)
        XCTAssertEqual(try JSONDecoder().decode(BeautySettings.self, from: data), s)
    }

    func testEveryFeatureAndFilterHasTitle() {
        XCTAssertTrue(BeautyFeature.allCases.allSatisfy { !$0.title.isEmpty && !$0.icon.isEmpty })
        XCTAssertTrue(FilterPreset.allCases.allSatisfy { !$0.title.isEmpty && !$0.swatch.isEmpty })
    }
}
