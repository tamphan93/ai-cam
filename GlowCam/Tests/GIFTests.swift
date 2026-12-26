import CoreGraphics
import ImageIO
import XCTest
@testable import GlowCam

final class GIFTests: XCTestCase {
    func testClampRange() {
        XCTAssertEqual(GIFPlan.clampRange(start: 2, end: 20, duration: 30), 2...8)        // tối đa 6s
        XCTAssertEqual(GIFPlan.clampRange(start: -1, end: 1, duration: 30), 0...1)
        let tail = GIFPlan.clampRange(start: 9.95, end: 12, duration: 10)
        XCTAssertLessThanOrEqual(tail.upperBound, 10)
        XCTAssertLessThan(tail.lowerBound, tail.upperBound)
    }

    func testTimes() {
        let t = GIFPlan.times(range: 1...2, fps: 10)
        XCTAssertEqual(t.count, 10)
        XCTAssertEqual(t.first, 1)
        XCTAssertEqual(t.last!, 1.9, accuracy: 1e-9)
    }

    func testBoomerangOrder() {
        XCTAssertEqual(GIFPlan.order(count: 4, boomerang: false), [0, 1, 2, 3])
        XCTAssertEqual(GIFPlan.order(count: 4, boomerang: true), [0, 1, 2, 3, 2, 1])
        XCTAssertEqual(GIFPlan.order(count: 2, boomerang: true), [0, 1])
        XCTAssertEqual(GIFPlan.order(count: 0, boomerang: true), [])
    }

    func testEncodeProducesAnimatedGIF() throws {
        let images = (0..<3).map { i in solid(gray: CGFloat(i) / 3) }
        let data = try XCTUnwrap(GIFEncoder.encode(images, frameDelay: 0.1))
        XCTAssertTrue(["GIF87a", "GIF89a"].contains(String(decoding: data.prefix(6), as: UTF8.self)))
        let source = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
        XCTAssertEqual(CGImageSourceGetCount(source), 3)
    }

    func testEncodeEmptyIsNil() {
        XCTAssertNil(GIFEncoder.encode([], frameDelay: 0.1))
    }

    private func solid(gray: CGFloat) -> CGImage {
        let ctx = CGContext(data: nil, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(gray: gray, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        return ctx.makeImage()!
    }
}
