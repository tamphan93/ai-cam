import CoreImage
import Metal
import UIKit

/// Pipeline làm đẹp bằng Core Image: gọn mặt / mắt to → mịn da → trắng da → hồng hào → filter màu.
/// Dùng chung cho camera live, quay video, ảnh chụp và trình sửa ảnh.
final class BeautyFilterEngine {
    static let shared = BeautyFilterEngine()

    let device: MTLDevice?
    let context: CIContext

    private init() {
        device = MTLCreateSystemDefaultDevice()
        if let device {
            context = CIContext(mtlDevice: device, options: [.cacheIntermediates: false])
        } else {
            context = CIContext(options: [.cacheIntermediates: false])
        }
    }

    // MARK: - Kernels (gọn mặt / mắt to)

    private static let kernels: (translate: CIWarpKernel, scale: CIWarpKernel)? = {
        guard let url = Bundle.main.url(forResource: "default", withExtension: "metallib"),
              let data = try? Data(contentsOf: url),
              let translate = try? CIWarpKernel(functionName: "translateWarp", fromMetalLibraryData: data),
              let scale = try? CIWarpKernel(functionName: "scaleWarp", fromMetalLibraryData: data)
        else { return nil }
        return (translate, scale)
    }()

    // MARK: - Public

    func apply(to input: CIImage, settings s: BeautySettings, faces: [FaceGeometry]) -> CIImage {
        let extent = input.extent
        var image = input

        if !faces.isEmpty, s.slim > 0.01 || s.bigEyes > 0.01 {
            image = reshape(image, faces: faces, settings: s)
        }
        if s.smoothing > 0.01 {
            image = smoothSkin(image, faces: faces, amount: s.smoothing)
        }
        if s.whitening > 0.01 {
            image = whiten(image, amount: s.whitening)
        }
        if s.rosy > 0.01 {
            image = rosy(image, amount: s.rosy)
        }
        image = s.filter.apply(to: image, intensity: s.filterIntensity)
        return image.cropped(to: extent)
    }

    /// Ảnh tĩnh: tự dò mặt rồi áp hiệu ứng, trả về UIImage.
    func render(_ image: CIImage, settings: BeautySettings, faces: [FaceGeometry]? = nil) -> UIImage? {
        let f = faces ?? FaceDetector.detect(in: image)
        let output = apply(to: image, settings: settings, faces: f)
        guard let cg = context.createCGImage(output, from: output.extent) else { return nil }
        return UIImage(cgImage: cg)
    }

    // MARK: - Mịn da

    /// Làm mờ vùng phẳng (da), giữ nét ở cạnh lớn (mắt, môi, tóc), giới hạn trong vùng mặt nếu có.
    private func smoothSkin(_ image: CIImage, faces: [FaceGeometry], amount: Double) -> CIImage {
        let extent = image.extent
        let scale = max(min(extent.width, extent.height) / 1080, 0.3)

        let blurred = image.clampedToExtent()
            .applyingGaussianBlur(sigma: (3 + 7 * amount) * scale)
            .cropped(to: extent)

        // Mặt nạ cạnh: dò cạnh trên ảnh đã làm mờ nhẹ để bỏ qua lỗ chân lông, chỉ giữ cạnh lớn.
        let edges = image
            .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0,
                                                             kCIInputBrightnessKey: 0,
                                                             kCIInputContrastKey: 1])
            .clampedToExtent()
            .applyingGaussianBlur(sigma: 1.5 * scale)
            .applyingFilter("CIEdges", parameters: [kCIInputIntensityKey: 6.0])
            .applyingGaussianBlur(sigma: 3 * scale)
            .cropped(to: extent)

        let strength = CGFloat(faces.isEmpty ? amount * 0.6 : amount)
        var mask = edges
            .applyingFilter("CIColorInvert")
            .colorMatrix(r: strength, g: strength, b: strength)

        if !faces.isEmpty {
            mask = mask.applyingFilter("CIMultiplyCompositing", parameters: [
                kCIInputBackgroundImageKey: faceMask(faces, extent: extent),
            ])
        }

        return blurred.applyingFilter("CIBlendWithMask", parameters: [
            kCIInputBackgroundImageKey: image,
            kCIInputMaskImageKey: mask,
        ]).cropped(to: extent)
    }

    /// Mặt nạ trắng ở vùng mặt, mờ dần ra ngoài.
    private func faceMask(_ faces: [FaceGeometry], extent: CGRect) -> CIImage {
        var mask = CIImage(color: .black).cropped(to: extent)
        for face in faces {
            let b = face.bounds
            let gradient = CIFilter(name: "CIRadialGradient", parameters: [
                "inputCenter": CIVector(x: b.midX, y: b.midY),
                "inputRadius0": max(b.width, b.height) * 0.45,
                "inputRadius1": max(b.width, b.height) * 0.75,
                "inputColor0": CIColor.white,
                "inputColor1": CIColor.black,
            ])?.outputImage?.cropped(to: extent)
            if let gradient {
                mask = gradient.applyingFilter("CIMaximumCompositing",
                                               parameters: [kCIInputBackgroundImageKey: mask])
            }
        }
        return mask
    }

    // MARK: - Trắng da / hồng hào

    private func whiten(_ image: CIImage, amount w: Double) -> CIImage {
        let w = CGFloat(w)
        return image
            .applyingFilter("CIToneCurve", parameters: [
                "inputPoint0": CIVector(x: 0, y: 0),
                "inputPoint1": CIVector(x: 0.25, y: 0.25 + 0.09 * w),
                "inputPoint2": CIVector(x: 0.5, y: 0.5 + 0.11 * w),
                "inputPoint3": CIVector(x: 0.75, y: 0.75 + 0.07 * w),
                "inputPoint4": CIVector(x: 1, y: 1),
            ])
            .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1 - 0.08 * w,
                                                             kCIInputBrightnessKey: 0,
                                                             kCIInputContrastKey: 1])
    }

    private func rosy(_ image: CIImage, amount r: Double) -> CIImage {
        let r = CGFloat(r)
        return image.colorMatrix(r: 1 + 0.05 * r, g: 1 - 0.02 * r, b: 1 + 0.01 * r,
                                 bias: (0.025 * r, 0, 0.012 * r))
    }

    // MARK: - Gọn mặt / mắt to

    private func reshape(_ input: CIImage, faces: [FaceGeometry], settings s: BeautySettings) -> CIImage {
        let extent = input.extent
        var image = input

        for face in faces {
            let b = face.bounds
            let faceWidth = b.width
            let center = face.nose ?? CGPoint(x: b.midX, y: b.midY)

            // Gọn mặt: kéo 2 điểm má/hàm vào phía mũi.
            if s.slim > 0.01, let kernel = Self.kernels?.translate {
                let cheeks: [CGPoint]
                if face.contour.count >= 5 {
                    let n = face.contour.count
                    cheeks = [face.contour[Int(Double(n - 1) * 0.22)],
                              face.contour[Int(Double(n - 1) * 0.78)]]
                } else {
                    let y = b.minY + b.height * 0.3   // gốc dưới-trái: hàm nằm gần minY
                    cheeks = [CGPoint(x: b.minX + b.width * 0.1, y: y),
                              CGPoint(x: b.maxX - b.width * 0.1, y: y)]
                }
                let radius = faceWidth * 0.32
                for p in cheeks {
                    let dx = center.x - p.x, dy = center.y - p.y
                    let len = max(sqrt(dx * dx + dy * dy), 1)
                    let push = faceWidth * 0.09 * CGFloat(s.slim)
                    let target = CGPoint(x: p.x + dx / len * push, y: p.y + dy / len * push)
                    image = warp(image, kernel: kernel, extent: extent, margin: radius,
                                 arguments: [CIVector(cgPoint: p), CIVector(cgPoint: target), NSNumber(value: Float(radius))])
                }
            }

            // Mắt to.
            if s.bigEyes > 0.01, let left = face.leftEye, let right = face.rightEye {
                let eyeDistance = hypot(right.x - left.x, right.y - left.y)
                let radius = eyeDistance * 0.45
                for eye in [left, right] {
                    if let kernel = Self.kernels?.scale {
                        image = warp(image, kernel: kernel, extent: extent, margin: radius,
                                     arguments: [CIVector(cgPoint: eye), NSNumber(value: Float(radius)),
                                                 NSNumber(value: Float(0.28 * s.bigEyes))])
                    } else {
                        // Dự phòng nếu không nạp được Metal kernel.
                        image = image.applyingFilter("CIBumpDistortion", parameters: [
                            kCIInputCenterKey: CIVector(cgPoint: eye),
                            kCIInputRadiusKey: radius,
                            kCIInputScaleKey: 0.3 * s.bigEyes,
                        ]).cropped(to: extent)
                    }
                }
            }
        }
        return image
    }

    private func warp(_ image: CIImage, kernel: CIWarpKernel, extent: CGRect,
                      margin: CGFloat, arguments: [Any]) -> CIImage {
        kernel.apply(extent: extent,
                     roiCallback: { _, rect in rect.insetBy(dx: -margin, dy: -margin) },
                     image: image.clampedToExtent(),
                     arguments: arguments)?.cropped(to: extent) ?? image
    }
}
