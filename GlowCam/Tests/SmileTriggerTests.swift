import CoreImage
import XCTest
@testable import GlowCam

final class SmileTriggerTests: XCTestCase {
    func testNeedsConsecutiveSmiles() {
        var t = SmileTrigger(required: 2, cooldown: 3)
        XCTAssertFalse(t.update(smiling: true, now: 0))
        XCTAssertFalse(t.update(smiling: false, now: 0.25))
        XCTAssertFalse(t.update(smiling: true, now: 0.5))
        XCTAssertTrue(t.update(smiling: true, now: 0.75))
    }

    func testCooldown() {
        var t = SmileTrigger(required: 1, cooldown: 3)
        XCTAssertTrue(t.update(smiling: true, now: 0))
        XCTAssertFalse(t.update(smiling: true, now: 1))
        XCTAssertFalse(t.update(smiling: true, now: 2.9))
        XCTAssertTrue(t.update(smiling: true, now: 3.1))
    }

    func testDetectorOnBlankImageNeverFires() {
        let d = SmileDetector()
        let blank = CIImage(color: .gray).cropped(to: CGRect(x: 0, y: 0, width: 320, height: 480))
        for i in 0..<10 { XCTAssertFalse(d.process(blank, now: Double(i))) }
    }
}
