import XCTest
@testable import GlowCam

final class FaceSmootherTests: XCTestCase {
    private func face(x: CGFloat, eyeY: CGFloat = 200) -> FaceGeometry {
        FaceGeometry(bounds: CGRect(x: x, y: 100, width: 200, height: 260),
                     leftEye: CGPoint(x: x + 50, y: eyeY), rightEye: CGPoint(x: x + 150, y: eyeY),
                     nose: CGPoint(x: x + 100, y: 180), contour: [CGPoint(x: x, y: 120), CGPoint(x: x + 200, y: 120)])
    }

    func testNoPreviousReturnsCurrent() {
        let f = [face(x: 0)]
        XCTAssertEqual(FaceSmoother.smooth(previous: [], current: f).first?.bounds, f[0].bounds)
    }

    func testBlendsNearbyFace() {
        let out = FaceSmoother.smooth(previous: [face(x: 0)], current: [face(x: 20)], alpha: 0.5)
        XCTAssertEqual(out[0].bounds.minX, 10, accuracy: 1e-9)
        XCTAssertEqual(out[0].leftEye!.x, 60, accuracy: 1e-9)
        XCTAssertEqual(out[0].contour[1].x, 210, accuracy: 1e-9)
    }

    func testFarFaceIsNotBlended() {
        let out = FaceSmoother.smooth(previous: [face(x: 0)], current: [face(x: 500)], alpha: 0.5)
        XCTAssertEqual(out[0].bounds.minX, 500)
    }

    func testMismatchedPointCountsUseNew() {
        var b = face(x: 10)
        b.contour = [.zero]
        let out = FaceSmoother.blend(face(x: 0), b, 0.5)
        XCTAssertEqual(out.contour, [.zero])
    }

    func testThermalThrottling() {
        var s = BeautySettings.default
        s.slim = 0.5; s.lipstick = 0.5; s.smoothing = 0.8
        XCTAssertEqual(s.throttled(for: .nominal), s)
        let serious = s.throttled(for: .serious)
        XCTAssertEqual(serious.slim, 0)
        XCTAssertEqual(serious.lipstick, 0.5)
        let critical = s.throttled(for: .critical)
        XCTAssertEqual(critical.lipstick, 0)
        XCTAssertEqual(critical.smoothing, 0.3)
    }
}
