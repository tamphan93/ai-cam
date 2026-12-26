import CoreImage
import XCTest
@testable import GlowCam

final class ImageAdjustmentsTests: XCTestCase {
    let image = CIImage(color: .red).cropped(to: CGRect(x: 0, y: 0, width: 400, height: 300))

    func testIdentity() {
        XCTAssertTrue(ImageAdjustments().isIdentity)
        XCTAssertEqual(ImageAdjustments().apply(to: image).extent, image.extent)
    }

    func testRotationSwapsDimensions() {
        var a = ImageAdjustments()
        a.rotate(clockwise: true)
        XCTAssertEqual(a.quarterTurns, 1)
        let out = a.apply(to: image)
        XCTAssertEqual(out.extent, CGRect(x: 0, y: 0, width: 300, height: 400))
        a.rotate(clockwise: false); a.rotate(clockwise: false)
        XCTAssertEqual(a.quarterTurns, 3)
    }

    func testCropSquareAfterRotation() {
        var a = ImageAdjustments()
        a.crop = .square
        XCTAssertEqual(a.apply(to: image).extent, CGRect(x: 0, y: 0, width: 300, height: 300))
        a.crop = .sixteenNine
        let wide = a.apply(to: image).extent
        XCTAssertEqual(wide.width / wide.height, 16.0 / 9.0, accuracy: 0.02)
    }

    func testColorAdjustKeepsExtent() {
        var a = ImageAdjustments()
        a.brightness = 0.5; a.warmth = -0.4; a.vignette = 1
        XCTAssertFalse(a.isIdentity)
        XCTAssertEqual(a.apply(to: image).extent, image.extent)
    }

    func testSubscript() {
        var a = ImageAdjustments()
        for p in ImageAdjustments.Param.allCases { a[p] = 0.3 }
        XCTAssertEqual(a.contrast, 0.3)
        XCTAssertEqual(a.vignette, 0.3)
        XCTAssertEqual(ImageAdjustments.Param.vignette.range, 0...1)
    }
}
