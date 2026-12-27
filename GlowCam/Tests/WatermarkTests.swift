import UIKit
import XCTest
@testable import GlowCam

final class WatermarkTests: XCTestCase {
    func testContent() {
        let date = Date(timeIntervalSince1970: 0)
        let utc = TimeZone(identifier: "UTC")!
        XCTAssertNil(Watermark.content(mode: .off, custom: "x", date: date))
        XCTAssertEqual(Watermark.content(mode: .date, custom: "", date: date, timeZone: utc), "01/01/1970 00:00")
        XCTAssertEqual(Watermark.content(mode: .text, custom: "  GlowCam  ", date: date), "GlowCam")
        XCTAssertNil(Watermark.content(mode: .text, custom: "   ", date: date))
        XCTAssertEqual(Watermark.content(mode: .text, custom: String(repeating: "a", count: 100), date: date)?.count, 40)
    }

    func testApplyKeepsSize() {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let img = UIGraphicsImageRenderer(size: CGSize(width: 300, height: 400), format: format).image { ctx in
            UIColor.black.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: 300, height: 400))
        }
        let out = Watermark.apply("Hello", to: img)
        XCTAssertEqual(out.size, img.size)
        XCTAssertTrue(Watermark.apply(nil, to: img) === img)
        XCTAssertEqual(Watermark.fontSize(for: CGSize(width: 1000, height: 2000)), 35, accuracy: 0.01)
    }
}
