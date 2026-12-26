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
    var leftEyeOutline: [CGPoint] = []
    var rightEyeOutline: [CGPoint] = []

    func translated(dx: CGFloat, dy: CGFloat) -> FaceGeometry {
        let t = CGAffineTransform(translationX: dx, y: dy)
        return FaceGeometry(bounds: bounds.applying(t),
                            leftEye: leftEye?.applying(t),
                            rightEye: rightEye?.applying(t),
                            nose: nose?.applying(t),
                            contour: contour.map { $0.applying(t) },
                            outerLips: outerLips.map { $0.applying(t) },
                            innerLips: innerLips.map { $0.applying(t) },
                            leftEyeOutline: leftEyeOutline.map { $0.applying(t) },
                            rightEyeOutline: rightEyeOutline.map { $0.applying(t) })
    }

    func scaled(by s: CGFloat) -> FaceGeometry {
        let t = CGAffineTransform(scaleX: s, y: s)
        return FaceGeometry(bounds: bounds.applying(t),
                            leftEye: leftEye?.applying(t),
                            rightEye: rightEye?.applying(t),
                            nose: nose?.applying(t),
                            contour: contour.map { $0.applying(t) },
                            outerLips: outerLips.map { $0.applying(t) },
                            innerLips: innerLips.map { $0.applying(t) },
                            leftEyeOutline: leftEyeOutline.map { $0.applying(t) },
                            rightEyeOutline: rightEyeOutline.map { $0.applying(t) })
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
                innerLips: lm?.innerLips?.pointsInImage(imageSize: size) ?? [],
                leftEyeOutline: lm?.leftEye?.pointsInImage(imageSize: size) ?? [],
                rightEyeOutline: lm?.rightEye?.pointsInImage(imageSize: size) ?? []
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
                self.latest = FaceSmoother.smooth(previous: self.latest, current: found, alpha: 0.6)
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

/// Làm mượt điểm mốc khuôn mặt giữa các lần dò (giảm rung hiệu ứng gọn mặt / mắt to / son).
enum FaceSmoother {
    /// `alpha` = trọng số của kết quả mới (1 = không làm mượt).
    static func smooth(previous: [FaceGeometry], current: [FaceGeometry], alpha: CGFloat = 0.5) -> [FaceGeometry] {
        guard !previous.isEmpty else { return current }
        return current.map { face in
            let c = CGPoint(x: face.bounds.midX, y: face.bounds.midY)
            guard let prev = previous.min(by: { distance($0.bounds, c) < distance($1.bounds, c) }),
                  distance(prev.bounds, c) < face.bounds.width * 0.5 else { return face }
            return blend(prev, face, alpha)
        }
    }

    private static func distance(_ r: CGRect, _ p: CGPoint) -> CGFloat {
        hypot(r.midX - p.x, r.midY - p.y)
    }

    static func lerp(_ a: CGPoint, _ b: CGPoint, _ t: CGFloat) -> CGPoint {
        CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
    }

    private static func blend(_ a: CGPoint?, _ b: CGPoint?, _ t: CGFloat) -> CGPoint? {
        guard let b else { return nil }
        guard let a else { return b }
        return lerp(a, b, t)
    }

    private static func blend(_ a: [CGPoint], _ b: [CGPoint], _ t: CGFloat) -> [CGPoint] {
        guard a.count == b.count else { return b }
        return zip(a, b).map { lerp($0, $1, t) }
    }

    static func blend(_ a: FaceGeometry, _ b: FaceGeometry, _ t: CGFloat) -> FaceGeometry {
        let origin = lerp(a.bounds.origin, b.bounds.origin, t)
        let size = CGSize(width: a.bounds.width + (b.bounds.width - a.bounds.width) * t,
                          height: a.bounds.height + (b.bounds.height - a.bounds.height) * t)
        return FaceGeometry(bounds: CGRect(origin: origin, size: size),
                            leftEye: blend(a.leftEye, b.leftEye, t),
                            rightEye: blend(a.rightEye, b.rightEye, t),
                            nose: blend(a.nose, b.nose, t),
                            contour: blend(a.contour, b.contour, t),
                            outerLips: blend(a.outerLips, b.outerLips, t),
                            innerLips: blend(a.innerLips, b.innerLips, t),
                            leftEyeOutline: blend(a.leftEyeOutline, b.leftEyeOutline, t),
                            rightEyeOutline: blend(a.rightEyeOutline, b.rightEyeOutline, t))
    }
}
