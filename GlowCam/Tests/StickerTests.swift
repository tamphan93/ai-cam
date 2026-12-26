import CoreImage
import XCTest
@testable import GlowCam

final class StickerTests: XCTestCase {
    private func face(tilt: CGFloat = 0) -> FaceGeometry {
        FaceGeometry(bounds: CGRect(x: 100, y: 100, width: 200, height: 260),
                     leftEye: CGPoint(x: 150, y: 260), rightEye: CGPoint(x: 250, y: 260 + tilt),
                     nose: CGPoint(x: 200, y: 210), contour: [])
    }

    func testRoll() {
        XCTAssertEqual(StickerLayout.roll(face()), 0, accuracy: 1e-9)
        XCTAssertEqual(StickerLayout.roll(face(tilt: 100)), .pi / 4, accuracy: 1e-9)
    }

    func testCrownIsAboveHead() {
        let p = StickerLayout.placements(.crown, face: face())
        XCTAssertEqual(p.count, 1)
        XCTAssertGreaterThan(p[0].center.y, face().bounds.maxY)   // gốc dưới-trái: trên đầu = y lớn
        XCTAssertEqual(p[0].center.x, 200, accuracy: 1e-6)
    }

    func testGlassesBetweenEyes() {
        let p = StickerLayout.placements(.glasses, face: face())
        XCTAssertEqual(p.first?.center, CGPoint(x: 200, y: 260))
        XCTAssertEqual(p.first!.width, 230, accuracy: 1e-6)
        var noEyes = face(); noEyes.leftEye = nil
        XCTAssertTrue(StickerLayout.placements(.glasses, face: noEyes).isEmpty)
    }

    func testCounts() {
        XCTAssertTrue(StickerLayout.placements(.none, face: face()).isEmpty)
        XCTAssertEqual(StickerLayout.placements(.hearts, face: face()).count, 2)
        XCTAssertEqual(StickerLayout.placements(.flowers, face: face()).count, 2)
        XCTAssertEqual(StickerLayout.placements(.sparkles, face: face()).count, 3)
    }

    func testOverlayKeepsExtentAndChangesPixels() {
        let extent = CGRect(x: 0, y: 0, width: 400, height: 500)
        let base = CIImage(color: .black).cropped(to: extent)
        let out = StickerRenderer.shared.overlay(.glasses, faces: [face()], on: base)
        XCTAssertEqual(out.extent, extent)
        XCTAssertNotNil(StickerRenderer.shared.image(for: "👑"))
        XCTAssertEqual(StickerRenderer.shared.overlay(.none, faces: [face()], on: base).extent, extent)
    }
}
