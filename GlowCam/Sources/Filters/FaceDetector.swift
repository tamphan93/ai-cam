import CoreImage
import CoreVideo
import Vision

/// Hình học khuôn mặt, toạ độ theo hệ của CIImage (gốc dưới-trái, đơn vị pixel).
struct FaceGeometry {
    var bounds: CGRect
    var leftEye: CGPoint?
    var rightEye: CGPoint?
    var nose: CGPoint?
    /// Đường viền hàm (từ thái dương bên này, qua cằm, sang bên kia).
    var contour: [CGPoint]
    var outerLips: [CGPoint] = []
    var innerLips: [CGPoint] = []

    func translated(dx: CGFloat, dy: CGFloat) -> FaceGeometry {
        let t = CGAffineTransform(translationX: dx, y: dy)
        return FaceGeometry(bounds: bounds.applying(t),
                            leftEye: leftEye?.applying(t),
                            rightEye: rightEye?.applying(t),
                            nose: nose?.applying(t),
                            contour: contour.map { $0.applying(t) },
                            outerLips: outerLips.map { $0.applying(t) },
                            innerLips: innerLips.map { $0.applying(t) })
    }

    func scaled(by s: CGFloat) -> FaceGeometry {
        let t = CGAffineTransform(scaleX: s, y: s)
        return FaceGeometry(bounds: bounds.applying(t),
                            leftEye: leftEye?.applying(t),
                            rightEye: rightEye?.applying(t),
                            nose: nose?.applying(t),
                            contour: contour.map { $0.applying(t) },
                            outerLips: outerLips.map { $0.applying(t) },
                            innerLips: innerLips.map { $0.applying(t) })
    }
}

enum FaceDetector {
    /// Ảnh phải "đứng thẳng" (orientation .up) và extent bắt đầu tại (0,0).
    static func detect(in image: CIImage) -> [FaceGeometry] {
        let handler = VNImageRequestHandler(ciImage: image, orientation: .up, options: [:])
        return run(handler, size: image.extent.size)
    }

    static func detect(pixelBuffer: CVPixelBuffer) -> [FaceGeometry] {
        let size = CGSize(width: CVPixelBufferGetWidth(pixelBuffer), height: CVPixelBufferGetHeight(pixelBuffer))
        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: .up, options: [:])
        return run(handler, size: size)
    }

    private static func run(_ handler: VNImageRequestHandler, size: CGSize) -> [FaceGeometry] {
        let request = VNDetectFaceLandmarksRequest()
        do { try handler.perform([request]) } catch { return [] }
        let w = Int(size.width), h = Int(size.height)
        return (request.results ?? []).map { obs in
            let lm = obs.landmarks
            func center(_ region: VNFaceLandmarkRegion2D?) -> CGPoint? {
                guard let pts = region?.pointsInImage(imageSize: size), !pts.isEmpty else { return nil }
                let sum = pts.reduce(CGPoint.zero) { CGPoint(x: $0.x + $1.x, y: $0.y + $1.y) }
                return CGPoint(x: sum.x / CGFloat(pts.count), y: sum.y / CGFloat(pts.count))
            }
            return FaceGeometry(
                bounds: VNImageRectForNormalizedRect(obs.boundingBox, w, h),
                leftEye: center(lm?.leftEye),
                rightEye: center(lm?.rightEye),
                nose: center(lm?.nose),
                contour: lm?.faceContour?.pointsInImage(imageSize: size) ?? [],
                outerLips: lm?.outerLips?.pointsInImage(imageSize: size) ?? [],
                innerLips: lm?.innerLips?.pointsInImage(imageSize: size) ?? []
            )
        }
    }
}

/// Theo dõi khuôn mặt trên luồng video: chạy Vision bất đồng bộ, luôn trả kết quả gần nhất
/// để không làm chậm khung hình.
final class FaceTracker {
    private let queue = DispatchQueue(label: "glowcam.face", qos: .userInitiated)
    private let lock = NSLock()
    private var latest: [FaceGeometry] = []
    private var busy = false

    func faces(for pixelBuffer: CVPixelBuffer) -> [FaceGeometry] {
        lock.lock()
        let current = latest
        let shouldRun = !busy
        if shouldRun { busy = true }
        lock.unlock()

        if shouldRun {
            queue.async { [weak self] in
                let found = FaceDetector.detect(pixelBuffer: pixelBuffer)
                guard let self else { return }
                self.lock.lock()
                self.latest = found
                self.busy = false
                self.lock.unlock()
            }
        }
        return current
    }

    func reset() {
        lock.lock(); latest = []; lock.unlock()
    }
}
