import AVFoundation
import CoreImage
import UIKit
import Vision

/// Trích khung hình chính xác từ video + chấm điểm "khung đẹp" bằng Vision.
enum FrameExtractor {
    /// Lấy đúng khung hình tại `seconds`, độ phân giải gốc.
    static func frame(from asset: AVAsset, at seconds: Double) async throws -> (UIImage, Double) {
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        let result = try await generator.image(at: CMTime(seconds: seconds, preferredTimescale: 600))
        return (UIImage(cgImage: result.image), result.actualTime.seconds)
    }

    /// Lấy nhiều khung chính xác (độ phân giải gốc) bằng 1 generator.
    static func frames(from asset: AVAsset, at times: [Double],
                       progress: (Double) -> Void) async -> [(UIImage, Double)] {
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        var out: [(UIImage, Double)] = []
        for (i, t) in times.enumerated() {
            if Task.isCancelled { break }
            if let r = try? await generator.image(at: CMTime(seconds: t, preferredTimescale: 600)) {
                out.append((UIImage(cgImage: r.image), r.actualTime.seconds))
            }
            progress(Double(i + 1) / Double(max(times.count, 1)))
        }
        return out
    }

    /// Ảnh nhỏ cho dải thumbnail.
    static func thumbnails(from asset: AVAsset, duration: Double, count: Int) async -> [UIImage] {
        guard duration > 0, count > 0 else { return [] }
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 160, height: 160)
        generator.requestedTimeToleranceBefore = CMTime(seconds: 0.5, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = CMTime(seconds: 0.5, preferredTimescale: 600)
        var images: [UIImage] = []
        for t in FrameRanking.evenlySpacedTimes(duration: duration, count: count) {
            if let result = try? await generator.image(at: CMTime(seconds: t, preferredTimescale: 600)) {
                images.append(UIImage(cgImage: result.image))
            }
        }
        return images
    }

    struct Suggestion: Identifiable {
        let id = UUID()
        let time: Double
        let score: Double        // 0...1
        let thumbnail: UIImage
        let hasFace: Bool
    }

    /// Lấy mẫu video, chấm điểm từng khung: chất lượng khuôn mặt (Vision: mắt mở, nét, góc mặt)
    /// + độ nét tổng thể. Trả về các khung tốt nhất (xem FrameRanking).
    static func suggestBestFrames(url: URL, maxResults: Int = 6,
                                  progress: @escaping (Double) -> Void) async -> [Suggestion] {
        let asset = AVURLAsset(url: url)
        guard let duration = try? await asset.load(.duration).seconds, duration > 0 else { return [] }

        let sampleCount = FrameRanking.sampleCount(duration: duration)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 720, height: 720)
        generator.requestedTimeToleranceBefore = CMTime(seconds: 0.05, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = CMTime(seconds: 0.05, preferredTimescale: 600)
        let context = CIContext(options: [.cacheIntermediates: false])

        var samples: [FrameRanking.Sample] = []
        var images: [CGImage] = []
        let times = FrameRanking.evenlySpacedTimes(duration: duration, count: sampleCount)
        for (i, t) in times.enumerated() {
            if Task.isCancelled { return [] }
            guard let result = try? await generator.image(at: CMTime(seconds: t, preferredTimescale: 600))
            else { continue }
            let cg = result.image
            samples.append(.init(time: result.actualTime.seconds,
                                 faceQuality: faceQuality(cg),
                                 sharpness: sharpness(cg, context: context)))
            images.append(cg)
            progress(Double(i + 1) / Double(times.count))
        }

        let ranked = FrameRanking.select(samples, maxResults: maxResults,
                                         minGap: FrameRanking.minGap(duration: duration, maxResults: maxResults))
        return ranked.map {
            Suggestion(time: $0.time, score: $0.score, thumbnail: UIImage(cgImage: images[$0.index]), hasFace: $0.hasFace)
        }
    }

    /// Tìm khung đẹp/nét nhất trong ±`window` giây quanh `center` (chống khung mờ do rung tay).
    static func bestNearby(url: URL, center: Double, window: Double = 0.5,
                           frameRate: Double, duration: Double) async -> Double? {
        let times = FrameRanking.windowTimes(center: center, window: window, frameRate: frameRate, duration: duration)
        guard !times.isEmpty else { return nil }
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 540, height: 540)
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        let context = CIContext(options: [.cacheIntermediates: false])
        var samples: [FrameRanking.Sample] = []
        for t in times {
            if Task.isCancelled { return nil }
            guard let r = try? await generator.image(at: CMTime(seconds: t, preferredTimescale: 600)) else { continue }
            samples.append(.init(time: r.actualTime.seconds, faceQuality: faceQuality(r.image),
                                 sharpness: sharpness(r.image, context: context)))
        }
        return FrameRanking.select(samples, maxResults: 1, minGap: 0).first?.time
    }

    /// Điểm chất lượng khuôn mặt tốt nhất trong khung (nil nếu không có mặt).
    static func faceQuality(_ image: CGImage) -> Double? {
        let request = VNDetectFaceCaptureQualityRequest()
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        try? handler.perform([request])
        let qualities = (request.results ?? []).compactMap { $0.faceCaptureQuality }
        return qualities.max().map { Double($0) }
    }

    /// Độ nét: trung bình cường độ cạnh (ảnh mờ do rung tay → điểm thấp).
    static func sharpness(_ image: CGImage, context: CIContext) -> Double {
        let ci = CIImage(cgImage: image)
        let avg = ci
            .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0])
            .applyingFilter("CIEdges", parameters: [kCIInputIntensityKey: 1.0])
            .applyingFilter("CIAreaAverage", parameters: [kCIInputExtentKey: CIVector(cgRect: ci.extent)])
        var pixel = [UInt8](repeating: 0, count: 4)
        context.render(avg, toBitmap: &pixel, rowBytes: 4,
                       bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
                       format: .RGBA8, colorSpace: nil)
        return Double(pixel[0]) / 255
    }
}
