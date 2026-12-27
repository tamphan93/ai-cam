import CoreImage
import XCTest
@testable import GlowCam

final class BokehTests: XCTestCase {
    private let extent = CGRect(x: 0, y: 0, width: 200, height: 200)
    private let ctx = CIContext()

    /// Ảnh sọc đen/trắng dọc mỗi 10px – làm mờ sẽ thay đổi giá trị pixel sát mép sọc.
    private var stripes: CIImage {
        CIFilter(name: "CIStripesGenerator", parameters: [
            "inputColor0": CIColor.white, "inputColor1": CIColor.black, "inputWidth": 10,
            "inputCenter": CIVector(x: 0, y: 0),
        ])!.outputImage!.cropped(to: extent)
    }

    private func red(_ image: CIImage, at p: CGPoint) -> Int {
        var px = [UInt8](repeating: 0, count: 4)
        ctx.render(image, toBitmap: &px, rowBytes: 4, bounds: CGRect(x: p.x, y: p.y, width: 1, height: 1),
                   format: .RGBA8, colorSpace: nil)
        return Int(px[0])
    }

    func testWhiteMaskKeepsSubjectSharp() {
        let mask = CIImage(color: .white).cropped(to: extent)
        let out = BeautyFilterEngine.shared.blurBackground(stripes, mask: mask, amount: 1)
        XCTAssertEqual(out.extent, extent)
        let p = CGPoint(x: 5, y: 100)
        assertNear(red(out, at: p), red(stripes, at: p), accuracy: 3)
    }

    func testBlackMaskBlursBackground() {
        let mask = CIImage(color: .black).cropped(to: extent)
        let out = BeautyFilterEngine.shared.blurBackground(stripes, mask: mask, amount: 1)
        // Sau khi mờ mạnh, sọc gần như hoà thành xám
        let v = red(out, at: CGPoint(x: 5, y: 100))
        XCTAssertTrue((60...200).contains(v), "giá trị \(v) chưa đủ mờ")
    }

    func testNoMaskMeansNoBokeh() {
        var s = BeautySettings.off
        s.bokeh = 1
        let out = BeautyFilterEngine.shared.apply(to: stripes, settings: s, faces: [], personMask: nil)
        assertNear(red(out, at: CGPoint(x: 5, y: 100)), red(stripes, at: CGPoint(x: 5, y: 100)), accuracy: 3)
    }

    func testScaledMaskCoversExtent() {
        var buffer: CVPixelBuffer?
        CVPixelBufferCreate(nil, 64, 48, kCVPixelFormatType_OneComponent8, nil, &buffer)
        let target = CGRect(x: 0, y: 0, width: 1080, height: 1920)
        let scaled = PersonSegmenter.scaled(try! XCTUnwrap(buffer), to: target)
        XCTAssertEqual(scaled.extent.width, target.width, accuracy: 0.5)
        XCTAssertEqual(scaled.extent.height, target.height, accuracy: 0.5)
    }
}

private func assertNear(_ a: Int, _ b: Int, accuracy: Int, file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertLessThanOrEqual(abs(a - b), accuracy, "\(a) vs \(b)", file: file, line: line)
}

final class NightModeTests: XCTestCase {
    func testParameters() {
        let zero = BeautyFilterEngine.nightParameters(0)
        XCTAssertEqual(zero.ev, 0)
        let full = BeautyFilterEngine.nightParameters(2)   // bị kẹp về 1
        XCTAssertEqual(full.ev, 0.7, accuracy: 1e-9)
        XCTAssertEqual(full.shadows, 0.8, accuracy: 1e-9)
    }

    func testBrightensDarkImage() {
        let extent = CGRect(x: 0, y: 0, width: 64, height: 64)
        let dark = CIImage(color: CIColor(red: 0.1, green: 0.1, blue: 0.1)).cropped(to: extent)
        var s = BeautySettings.off
        s.night = 1
        let out = BeautyFilterEngine.shared.apply(to: dark, settings: s, faces: [])
        XCTAssertEqual(out.extent, extent)
        var a = [UInt8](repeating: 0, count: 4), b = a
        let ctx = CIContext()
        let px = CGRect(x: 32, y: 32, width: 1, height: 1)
        ctx.render(dark, toBitmap: &a, rowBytes: 4, bounds: px, format: .RGBA8, colorSpace: nil)
        ctx.render(out, toBitmap: &b, rowBytes: 4, bounds: px, format: .RGBA8, colorSpace: nil)
        XCTAssertGreaterThan(Int(b[0]), Int(a[0]) + 5)
    }
}
