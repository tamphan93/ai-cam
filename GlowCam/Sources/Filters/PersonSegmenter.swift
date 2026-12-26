import CoreImage
import CoreVideo
import Vision

/// Tách người khỏi nền (Vision person segmentation) cho hiệu ứng xoá phông.
enum PersonSegmenter {
    static func mask(pixelBuffer: CVPixelBuffer,
                     quality: VNGeneratePersonSegmentationRequest.QualityLevel = .balanced) -> CVPixelBuffer? {
        run(VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: .up, options: [:]), quality: quality)
    }

    /// Mặt nạ đã co giãn khớp `image.extent` (trắng = người).
    static func mask(for image: CIImage,
                     quality: VNGeneratePersonSegmentationRequest.QualityLevel = .accurate) -> CIImage? {
        guard let buffer = run(VNImageRequestHandler(ciImage: image, orientation: .up, options: [:]), quality: quality)
        else { return nil }
        return scaled(buffer, to: image.extent)
    }

    /// Co giãn mặt nạ (độ phân giải thấp) phủ đúng `extent`.
    static func scaled(_ mask: CVPixelBuffer, to extent: CGRect) -> CIImage {
        let m = CIImage(cvPixelBuffer: mask)
        guard m.extent.width > 0, m.extent.height > 0 else { return m }
        return m.transformed(by: CGAffineTransform(scaleX: extent.width / m.extent.width,
                                                   y: extent.height / m.extent.height))
            .transformed(by: CGAffineTransform(translationX: extent.minX, y: extent.minY))
    }

    private static func run(_ handler: VNImageRequestHandler,
                            quality: VNGeneratePersonSegmentationRequest.QualityLevel) -> CVPixelBuffer? {
        let request = VNGeneratePersonSegmentationRequest()
        request.qualityLevel = quality
        request.outputPixelFormat = kCVPixelFormatType_OneComponent8
        do { try handler.perform([request]) } catch { return nil }
        return request.results?.first?.pixelBuffer
    }
}

/// Chạy tách nền bất đồng bộ trên luồng video, luôn trả mặt nạ gần nhất.
final class SegmentationTracker {
    private let queue = DispatchQueue(label: "glowcam.segment", qos: .userInitiated)
    private let lock = NSLock()
    private var latest: CVPixelBuffer?
    private var busy = false

    func mask(for pixelBuffer: CVPixelBuffer) -> CVPixelBuffer? {
        lock.lock()
        let current = latest
        let shouldRun = !busy
        if shouldRun { busy = true }
        lock.unlock()
        if shouldRun {
            queue.async { [weak self] in
                let m = PersonSegmenter.mask(pixelBuffer: pixelBuffer)
                guard let self else { return }
                self.lock.lock()
                if let m { self.latest = m }
                self.busy = false
                self.lock.unlock()
            }
        }
        return current
    }

    func reset() {
        lock.lock(); latest = nil; lock.unlock()
    }
}
