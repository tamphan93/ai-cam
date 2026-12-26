import CoreImage
import XCTest
@testable import GlowCam

final class MakeupGeometryTests: XCTestCase {
    func testCheekCentersAreBelowAndOutsideEyes() {
        let face = FaceGeometry(bounds: CGRect(x: 100, y: 100, width: 200, height: 260),
                                leftEye: CGPoint(x: 150, y: 260), rightEye: CGPoint(x: 250, y: 260),
                                nose: CGPoint(x: 200, y: 210), contour: [])
        let cheeks = BeautyFilterEngine.cheekCenters(face)
        XCTAssertEqual(cheeks.count, 2)
        XCTAssertLessThan(cheeks[0].x, 150)       // lệch ra ngoài bên trái
        XCTAssertGreaterThan(cheeks[1].x, 250)    // lệch ra ngoài bên phải
        XCTAssertTrue(cheeks.allSatisfy { $0.y < 260 })  // dưới mắt (gốc dưới-trái)
    }

    func testPolygonMaskCoversLipsAndMatchesExtent() {
        let extent = CGRect(x: 0, y: 0, width: 400, height: 400)
        let outer = [CGPoint(x: 150, y: 150), CGPoint(x: 250, y: 150), CGPoint(x: 250, y: 200), CGPoint(x: 150, y: 200)]
        guard let mask = BeautyFilterEngine.polygonMask(outer: outer, inner: [], extent: extent, feather: 2) else {
            return XCTFail("mask nil")
        }
        XCTAssertEqual(mask.extent, extent)

        let ctx = CIContext()
        func value(at p: CGPoint) -> UInt8 {
            var px = [UInt8](repeating: 0, count: 4)
            ctx.render(mask, toBitmap: &px, rowBytes: 4, bounds: CGRect(x: p.x, y: p.y, width: 1, height: 1),
                       format: .RGBA8, colorSpace: nil)
            return px[0]
        }
        XCTAssertGreaterThan(value(at: CGPoint(x: 200, y: 175)), 200)   // giữa môi: trắng
        XCTAssertLessThan(value(at: CGPoint(x: 20, y: 20)), 10)         // ngoài: đen
    }

    func testPolygonMaskNeedsThreePoints() {
        XCTAssertNil(BeautyFilterEngine.polygonMask(outer: [.zero, CGPoint(x: 1, y: 1)], inner: [],
                                                    extent: CGRect(x: 0, y: 0, width: 10, height: 10), feather: 1))
    }
}

final class EyeTeethTests: XCTestCase {
    private let extent = CGRect(x: 0, y: 0, width: 400, height: 400)
    private let ctx = CIContext()

    private func value(_ image: CIImage, at p: CGPoint) -> (Int, Int, Int) {
        var px = [UInt8](repeating: 0, count: 4)
        ctx.render(image, toBitmap: &px, rowBytes: 4, bounds: CGRect(x: p.x, y: p.y, width: 1, height: 1),
                   format: .RGBA8, colorSpace: nil)
        return (Int(px[0]), Int(px[1]), Int(px[2]))
    }

    private func square(_ x: CGFloat, _ y: CGFloat, _ s: CGFloat) -> [CGPoint] {
        [CGPoint(x: x, y: y), CGPoint(x: x + s, y: y), CGPoint(x: x + s, y: y + s), CGPoint(x: x, y: y + s)]
    }

    private var face: FaceGeometry {
        FaceGeometry(bounds: CGRect(x: 50, y: 50, width: 300, height: 300),
                     leftEye: CGPoint(x: 130, y: 260), rightEye: CGPoint(x: 270, y: 260),
                     nose: CGPoint(x: 200, y: 200), contour: [],
                     innerLips: square(170, 100, 60),
                     leftEyeOutline: square(110, 250, 40), rightEyeOutline: square(250, 250, 40))
    }

    func testTeethWhiteningOnlyInsideMouth() {
        let yellow = CIImage(color: CIColor(red: 0.8, green: 0.7, blue: 0.3)).cropped(to: extent)
        var s = BeautySettings.off
        s.teeth = 1
        let out = BeautyFilterEngine.shared.apply(to: yellow, settings: s, faces: [face])
        let inside = value(out, at: CGPoint(x: 200, y: 130))
        let outside = value(out, at: CGPoint(x: 20, y: 20))
        let original = value(yellow, at: CGPoint(x: 20, y: 20))
        assertNear(outside.0, original.0, accuracy: 2)
        XCTAssertGreaterThan(inside.2, original.2 + 20)          // bớt vàng: kênh xanh dương tăng
    }

    func testEyeBrighteningOnlyInsideEyes() {
        let gray = CIImage(color: CIColor(red: 0.4, green: 0.4, blue: 0.4)).cropped(to: extent)
        var s = BeautySettings.off
        s.eyeBright = 1
        let out = BeautyFilterEngine.shared.apply(to: gray, settings: s, faces: [face])
        XCTAssertGreaterThan(value(out, at: CGPoint(x: 130, y: 270)).0, value(gray, at: CGPoint(x: 130, y: 270)).0)
        assertNear(value(out, at: CGPoint(x: 200, y: 20)).0, value(gray, at: CGPoint(x: 200, y: 20)).0, accuracy: 2)
    }
}

private func assertNear(_ a: Int, _ b: Int, accuracy: Int, file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertLessThanOrEqual(abs(a - b), accuracy, file: file, line: line)
}
