import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Kế hoạch khung hình cho GIF (thuần, có test).
enum GIFPlan {
    static let maxDuration: Double = 6

    /// Giới hạn đoạn [start, end] trong video và không dài quá `maxDuration`.
    static func clampRange(start: Double, end: Double, duration: Double) -> ClosedRange<Double> {
        let s = min(max(start, 0), max(duration - 0.1, 0))
        var e = min(max(end, s + 0.1), duration)
        e = min(e, s + maxDuration)
        return s...max(e, s)
    }

    /// Mốc thời gian lấy khung theo `fps`.
    static func times(range: ClosedRange<Double>, fps: Double) -> [Double] {
        guard fps > 0 else { return [] }
        let count = max(1, Int(((range.upperBound - range.lowerBound) * fps).rounded()))
        return (0..<count).map { range.lowerBound + Double($0) / fps }
    }

    /// Thứ tự phát: thường hoặc boomerang (đi rồi quay lại, không lặp 2 khung đầu/cuối).
    static func order(count: Int, boomerang: Bool) -> [Int] {
        guard count > 0 else { return [] }
        let forward = Array(0..<count)
        guard boomerang, count > 2 else { return forward }
        return forward + forward.dropFirst().dropLast().reversed()
    }
}

enum GIFEncoder {
    /// Mã hoá ảnh động GIF. `loopCount` 0 = lặp vô hạn.
    static func encode(_ images: [CGImage], frameDelay: Double, loopCount: Int = 0) -> Data? {
        guard !images.isEmpty else { return nil }
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, UTType.gif.identifier as CFString, images.count, nil)
        else { return nil }
        let fileProps: [String: Any] = [
            kCGImagePropertyGIFDictionary as String: [kCGImagePropertyGIFLoopCount as String: loopCount],
        ]
        CGImageDestinationSetProperties(dest, fileProps as CFDictionary)
        let frameProps: [String: Any] = [
            kCGImagePropertyGIFDictionary as String: [
                kCGImagePropertyGIFDelayTime as String: frameDelay,
                kCGImagePropertyGIFUnclampedDelayTime as String: frameDelay,
            ],
        ]
        for image in images {
            CGImageDestinationAddImage(dest, image, frameProps as CFDictionary)
        }
        guard CGImageDestinationFinalize(dest) else { return nil }
        return data as Data
    }
}
