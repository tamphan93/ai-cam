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
