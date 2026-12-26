import XCTest
@testable import GlowCam

final class CameraGeometryTests: XCTestCase {
    let full = CGRect(x: 0, y: 0, width: 1080, height: 1920)

    func testCropRects() {
        XCTAssertEqual(AspectRatio.full.cropRect(for: full), full)
        XCTAssertEqual(AspectRatio.threeFour.cropRect(for: full), CGRect(x: 0, y: 240, width: 1080, height: 1440))
        XCTAssertEqual(AspectRatio.square.cropRect(for: full), CGRect(x: 0, y: 420, width: 1080, height: 1080))
    }

    func testCropOfWideImageKeepsHeight() {
        let wide = CGRect(x: 0, y: 0, width: 2000, height: 1000)
        XCTAssertEqual(AspectRatio.square.cropRect(for: wide), CGRect(x: 500, y: 0, width: 1000, height: 1000))
    }

    func testCycling() {
        XCTAssertEqual(AspectRatio.full.next, .threeFour)
        XCTAssertEqual(AspectRatio.square.next, .full)
        XCTAssertEqual(SelfTimer.off.next, .three)
        XCTAssertEqual(SelfTimer.ten.next, .off)
    }

    func testDisplayRectFillAndFit() {
        let image = CGSize(width: 1080, height: 1080)
        let view = CGSize(width: 390, height: 844)
        let fit = PreviewGeometry.displayRect(imageSize: image, viewSize: view, fill: false)
        XCTAssertEqual(fit.width, 390, accuracy: 0.001)
        XCTAssertEqual(fit.midY, 422, accuracy: 0.001)
        let fill = PreviewGeometry.displayRect(imageSize: image, viewSize: view, fill: true)
        XCTAssertEqual(fill.height, 844, accuracy: 0.001)
        XCTAssertEqual(fill.midX, 195, accuracy: 0.001)
    }

    func testNormalizedPointOutsideImageIsNil() {
        let image = CGSize(width: 100, height: 100)
        let view = CGSize(width: 100, height: 300)
        XCTAssertNil(PreviewGeometry.normalizedPoint(CGPoint(x: 50, y: 10), imageSize: image, viewSize: view, fill: false))
        let p = PreviewGeometry.normalizedPoint(CGPoint(x: 25, y: 150), imageSize: image, viewSize: view, fill: false)
        XCTAssertEqual(p, CGPoint(x: 0.25, y: 0.5))
    }

    func testToFullFrame() {
        let crop = AspectRatio.square.cropRect(for: full)   // y 420...1500
        let topLeft = PreviewGeometry.toFullFrame(.zero, crop: crop, full: full)
        XCTAssertEqual(topLeft.x, 0, accuracy: 1e-9)
        XCTAssertEqual(topLeft.y, 420.0 / 1920.0, accuracy: 1e-9)
        let center = PreviewGeometry.toFullFrame(CGPoint(x: 0.5, y: 0.5), crop: crop, full: full)
        XCTAssertEqual(center.x, 0.5, accuracy: 1e-9)
        XCTAssertEqual(center.y, 0.5, accuracy: 1e-9)
    }

    func testDevicePoint() {
        // Góc trên-trái màn hình dọc, camera sau → (0, 1) trên cảm biến
        XCTAssertEqual(PreviewGeometry.devicePoint(fromPortrait: .zero, mirrored: false), CGPoint(x: 0, y: 1))
        XCTAssertEqual(PreviewGeometry.devicePoint(fromPortrait: .zero, mirrored: true), CGPoint(x: 0, y: 0))
        XCTAssertEqual(PreviewGeometry.devicePoint(fromPortrait: CGPoint(x: 0.5, y: 0.5), mirrored: false),
                       CGPoint(x: 0.5, y: 0.5))
    }
}

final class FlashModeTests: XCTestCase {
    func testCycle() {
        XCTAssertEqual(FlashMode.off.next, .auto)
        XCTAssertEqual(FlashMode.on.next, .off)
    }

    func testScreenFlashOnlyFrontAndOn() {
        XCTAssertTrue(FlashMode.on.usesScreenFlash(front: true))
        XCTAssertFalse(FlashMode.auto.usesScreenFlash(front: true))
        XCTAssertFalse(FlashMode.on.usesScreenFlash(front: false))
    }

    func testTorchOnlyBackAndOn() {
        XCTAssertTrue(FlashMode.on.usesTorchForVideo(front: false))
        XCTAssertFalse(FlashMode.on.usesTorchForVideo(front: true))
        XCTAssertFalse(FlashMode.auto.usesTorchForVideo(front: false))
    }
}

final class BurstPolicyTests: XCTestCase {
    func testLimit() {
        XCTAssertTrue(BurstPolicy.shouldContinue(taken: 0))
        XCTAssertTrue(BurstPolicy.shouldContinue(taken: BurstPolicy.maxCount - 1))
        XCTAssertFalse(BurstPolicy.shouldContinue(taken: BurstPolicy.maxCount))
        XCTAssertEqual(1 / BurstPolicy.interval, 4, accuracy: 0.001)
    }
}
