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

    func apply(to input: CIImage, settings s: BeautySettings, faces: [FaceGeometry],
               personMask: CIImage? = nil) -> CIImage {
        let extent = input.extent
        var image = input

        if s.night > 0.01 {
            image = nightBoost(image, amount: s.night)
        }
        if !faces.isEmpty, s.slim > 0.01 || s.bigEyes > 0.01 {
            image = reshape(image, faces: faces, settings: s)
        }
        if s.smoothing > 0.01 {
            image = smoothSkin(image, faces: faces, amount: s.smoothing)
        }
        if !faces.isEmpty, s.lipstick > 0.01 || s.blush > 0.01 || s.eyeBright > 0.01 || s.teeth > 0.01 {
            image = makeup(image, faces: faces, settings: s)
        }
        if s.whitening > 0.01 {
            image = whiten(image, amount: s.whitening)
        }
        if s.rosy > 0.01 {
            image = rosy(image, amount: s.rosy)
        }
        if s.bokeh > 0.01, let personMask {
            image = blurBackground(image, mask: personMask, amount: s.bokeh)
        }
        if s.sharpen > 0.01 {
            image = image.applyingFilter("CISharpenLuminance", parameters: [
                kCIInputSharpnessKey: 0.8 * s.sharpen,
                kCIInputRadiusKey: 1.5 * max(min(extent.width, extent.height) / 1080, 0.5),
            ]).cropped(to: extent)
        }
        image = s.filter.apply(to: image, intensity: s.filterIntensity)
        // Sticker vẽ sau bộ lọc để giữ màu gốc của sticker
        image = StickerRenderer.shared.overlay(s.sticker, faces: faces, on: image.cropped(to: extent))
        return image.cropped(to: extent)
    }

    /// Ảnh tĩnh: tự dò mặt rồi áp hiệu ứng, trả về UIImage.
    func render(_ image: CIImage, settings: BeautySettings, faces: [FaceGeometry]? = nil,
                adjustments: ImageAdjustments = ImageAdjustments(), personMask: CIImage? = nil) -> UIImage? {
        let f = faces ?? FaceDetector.detect(in: image)
        let mask = settings.bokeh > 0.01 ? (personMask ?? PersonSegmenter.mask(for: image)) : nil
        var output = apply(to: image, settings: settings, faces: f, personMask: mask)
        if !adjustments.isIdentity { output = adjustments.apply(to: output) }
        guard let cg = context.createCGImage(output, from: output.extent) else { return nil }
        return UIImage(cgImage: cg)
    }

    // MARK: - Xoá phông

    /// Làm mờ nền, giữ người (mặt nạ trắng = người), viền mặt nạ được làm mềm.
    func blurBackground(_ image: CIImage, mask: CIImage, amount: Double) -> CIImage {
        let extent = image.extent
        let scale = max(min(extent.width, extent.height) / 1080, 0.3)
        let blurred = image.clampedToExtent()
            .applyingGaussianBlur(sigma: (4 + 22 * amount) * scale)
            .cropped(to: extent)
        let softMask = mask.clampedToExtent()
            .applyingGaussianBlur(sigma: 3 * scale)
            .cropped(to: extent)
        return image.applyingFilter("CIBlendWithMask", parameters: [
            kCIInputBackgroundImageKey: blurred,
            kCIInputMaskImageKey: softMask,
        ]).cropped(to: extent)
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

    // MARK: - Trang điểm (son môi, má hồng)

    private func makeup(_ input: CIImage, faces: [FaceGeometry], settings s: BeautySettings) -> CIImage {
        let extent = input.extent
        var image = input

        if s.lipstick > 0.01 {
            let c = s.lipColor.rgb
            let tinted = CIImage(color: CIColor(red: c.r, green: c.g, blue: c.b))
                .cropped(to: extent)
                .applyingFilter("CISoftLightBlendMode", parameters: [kCIInputBackgroundImageKey: image])
                // Soft light khá nhẹ → chồng thêm multiply cho màu son rõ hơn
                .applyingFilter("CIMultiplyBlendMode", parameters: [
                    kCIInputBackgroundImageKey: CIImage(color: CIColor(red: 0.5 + c.r / 2, green: 0.5 + c.g / 2, blue: 0.5 + c.b / 2)).cropped(to: extent),
                ])
            var mask = CIImage(color: .black).cropped(to: extent)
            for face in faces {
                let feather = max(face.bounds.width * 0.012, 1)
                if let lips = Self.polygonMask(outer: face.outerLips, inner: face.innerLips,
                                               extent: extent, feather: feather) {
                    mask = lips.applyingFilter("CIMaximumCompositing", parameters: [kCIInputBackgroundImageKey: mask])
                }
            }
            let k = CGFloat(0.85 * s.lipstick)
            image = tinted.applyingFilter("CIBlendWithMask", parameters: [
                kCIInputBackgroundImageKey: image,
                kCIInputMaskImageKey: mask.colorMatrix(r: k, g: k, b: k),
            ]).cropped(to: extent)
        }

        if s.eyeBright > 0.01 {
            // Sáng mắt: tăng sáng + tương phản + nét trong vùng mắt
            let k = CGFloat(s.eyeBright)
            let bright = image
                .applyingFilter("CIColorControls", parameters: [kCIInputBrightnessKey: 0.06 * k,
                                                                 kCIInputContrastKey: 1 + 0.15 * k,
                                                                 kCIInputSaturationKey: 1.0])
                .applyingFilter("CISharpenLuminance", parameters: [kCIInputSharpnessKey: 0.6 * k])
                .cropped(to: extent)
            var mask = CIImage(color: .black).cropped(to: extent)
            for face in faces {
                let feather = max(face.bounds.width * 0.01, 1)
                for outline in [face.leftEyeOutline, face.rightEyeOutline] {
                    if let m = Self.polygonMask(outer: outline, inner: [], extent: extent, feather: feather) {
                        mask = m.applyingFilter("CIMaximumCompositing", parameters: [kCIInputBackgroundImageKey: mask])
                    }
                }
            }
            image = bright.applyingFilter("CIBlendWithMask", parameters: [
                kCIInputBackgroundImageKey: image,
                kCIInputMaskImageKey: mask.colorMatrix(r: k, g: k, b: k),
            ]).cropped(to: extent)
        }

        if s.teeth > 0.01 {
            // Trắng răng: giảm vàng (bão hoà) + tăng phơi sáng trong vùng miệng mở (môi trong)
            let k = CGFloat(s.teeth)
            let white = image
                .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1 - 0.65 * k,
                                                                 kCIInputBrightnessKey: 0.0,
                                                                 kCIInputContrastKey: 1.0])
                .applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: 0.45 * k])
                .cropped(to: extent)
            var mask = CIImage(color: .black).cropped(to: extent)
            for face in faces {
                let feather = max(face.bounds.width * 0.008, 1)
                if let m = Self.polygonMask(outer: face.innerLips, inner: [], extent: extent, feather: feather) {
                    mask = m.applyingFilter("CIMaximumCompositing", parameters: [kCIInputBackgroundImageKey: mask])
                }
            }
            image = white.applyingFilter("CIBlendWithMask", parameters: [
                kCIInputBackgroundImageKey: image,
                kCIInputMaskImageKey: mask.colorMatrix(r: 0.9 * k, g: 0.9 * k, b: 0.9 * k),
            ]).cropped(to: extent)
        }

        if s.blush > 0.01 {
            let blushColor = CIImage(color: CIColor(red: 1.0, green: 0.42, blue: 0.52)).cropped(to: extent)
                .applyingFilter("CISoftLightBlendMode", parameters: [kCIInputBackgroundImageKey: image])
            var mask = CIImage(color: .black).cropped(to: extent)
            for face in faces {
                for cheek in Self.cheekCenters(face) {
                    let r = face.bounds.width * 0.2
                    if let g = CIFilter(name: "CIRadialGradient", parameters: [
                        "inputCenter": CIVector(cgPoint: cheek),
                        "inputRadius0": r * 0.2,
                        "inputRadius1": r,
                        "inputColor0": CIColor.white,
                        "inputColor1": CIColor.black,
                    ])?.outputImage?.cropped(to: extent) {
                        mask = g.applyingFilter("CIMaximumCompositing", parameters: [kCIInputBackgroundImageKey: mask])
                    }
                }
            }
            let k = CGFloat(0.9 * s.blush)
            image = blushColor.applyingFilter("CIBlendWithMask", parameters: [
                kCIInputBackgroundImageKey: image,
                kCIInputMaskImageKey: mask.colorMatrix(r: k, g: k, b: k),
            ]).cropped(to: extent)
        }
        return image
    }

    /// Tâm 2 gò má: dưới mắt, lệch ra phía ngoài mặt.
    static func cheekCenters(_ face: FaceGeometry) -> [CGPoint] {
        let b = face.bounds
        let eyes = [face.leftEye, face.rightEye].compactMap { $0 }
        if eyes.count == 2 {
            return eyes.map { eye in
                let outward: CGFloat = eye.x >= b.midX ? 1 : -1
                return CGPoint(x: eye.x + outward * b.width * 0.05, y: eye.y - b.height * 0.27)
            }
        }
        // Dự phòng khi không có điểm mắt (gốc dưới-trái: má ở khoảng 40% chiều cao từ dưới lên)
        return [CGPoint(x: b.minX + b.width * 0.25, y: b.minY + b.height * 0.4),
                CGPoint(x: b.maxX - b.width * 0.25, y: b.minY + b.height * 0.4)]
    }

    /// Mặt nạ đa giác (môi ngoài trừ môi trong), viền mờ `feather`. Toạ độ Core Image.
    static func polygonMask(outer: [CGPoint], inner: [CGPoint], extent: CGRect, feather: CGFloat) -> CIImage? {
        guard outer.count >= 3 else { return nil }
        let xs = outer.map(\.x), ys = outer.map(\.y)
        let box = CGRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
            .insetBy(dx: -feather * 3, dy: -feather * 3)
            .intersection(extent)
            .integral
        let w = Int(box.width), h = Int(box.height)
        guard w > 0, h > 0,
              let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceGray(),
                                  bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
        // CGContext và Core Image cùng gốc dưới-trái → chỉ cần dịch.
        ctx.translateBy(x: -box.minX, y: -box.minY)
        let path = CGMutablePath()
        path.addLines(between: outer)
        path.closeSubpath()
        if inner.count >= 3 {
            path.addLines(between: inner)
            path.closeSubpath()
        }
        ctx.setFillColor(gray: 1, alpha: 1)
        ctx.addPath(path)
        ctx.fillPath(using: .evenOdd)
        guard let cg = ctx.makeImage() else { return nil }
        return CIImage(cgImage: cg)
            .transformed(by: CGAffineTransform(translationX: box.minX, y: box.minY))
            .clampedToExtent()
            .applyingGaussianBlur(sigma: feather)
            .cropped(to: box)
            .composited(over: CIImage(color: .black).cropped(to: extent))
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

    /// Thông số chế độ đêm theo mức 0...1. Thuần – có test.
    static func nightParameters(_ amount: Double) -> (ev: Double, shadows: Double, noise: Double) {
        let k = min(max(amount, 0), 1)
        return (ev: 0.7 * k, shadows: 0.8 * k, noise: 0.02 + 0.04 * k)
    }

    /// Chế độ đêm: khử nhiễu, nâng vùng tối, tăng phơi sáng.
    private func nightBoost(_ input: CIImage, amount: Double) -> CIImage {
        let p = Self.nightParameters(amount)
        return input
            .applyingFilter("CINoiseReduction", parameters: ["inputNoiseLevel": p.noise, "inputSharpness": 0.4])
            .applyingFilter("CIHighlightShadowAdjust", parameters: ["inputShadowAmount": p.shadows,
                                                                    "inputHighlightAmount": 1.0])
            .applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: p.ev])
            .cropped(to: input.extent)
    }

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
