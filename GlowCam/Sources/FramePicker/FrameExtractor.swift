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

    /// Ảnh nhỏ cho dải thumbnail.
    static func thumbnails(from asset: AVAsset, duration: Double, count: Int) async -> [UIImage] {
        guard duration > 0, count > 0 else { return [] }
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 160, height: 160)
        generator.requestedTimeToleranceBefore = CMTime(seconds: 0.5, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = CMTime(seconds: 0.5, preferredTimescale: 600)
        var images: [UIImage] = []
        for i in 0..<count {
            let t = duration * (Double(i) + 0.5) / Double(count)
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
    /// + độ nét tổng thể. Trả về các khung tốt nhất, cách nhau tối thiểu `minGap` giây.
    static func suggestBestFrames(url: URL, maxResults: Int = 6,
                                  progress: @escaping (Double) -> Void) async -> [Suggestion] {
        let asset = AVURLAsset(url: url)
        guard let duration = try? await asset.load(.duration).seconds, duration > 0 else { return [] }

        let sampleCount = max(8, min(48, Int(duration * 4)))
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 720, height: 720)
        generator.requestedTimeToleranceBefore = CMTime(seconds: 0.05, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = CMTime(seconds: 0.05, preferredTimescale: 600)
        let context = CIContext(options: [.cacheIntermediates: false])

        var raw: [(time: Double, face: Double?, sharp: Double, image: CGImage)] = []
        for i in 0..<sampleCount {
            if Task.isCancelled { return [] }
            let t = duration * (Double(i) + 0.5) / Double(sampleCount)
            guard let result = try? await generator.image(at: CMTime(seconds: t, preferredTimescale: 600))
            else { continue }
            let cg = result.image
            raw.append((result.actualTime.seconds, faceQuality(cg), sharpness(cg, context: context), cg))
            progress(Double(i + 1) / Double(sampleCount))
        }
        guard !raw.isEmpty else { return [] }

        let maxSharp = max(raw.map(\.sharp).max() ?? 1, 0.0001)
        let anyFace = raw.contains { $0.face != nil }
        let scored = raw.map { r -> (Double, Double, CGImage, Bool) in
            let sharpN = r.sharp / maxSharp
            let score: Double
            if anyFace {
                // Khung không có mặt bị trừ điểm nếu video có người.
                score = r.face.map { 0.7 * $0 + 0.3 * sharpN } ?? 0.25 * sharpN
            } else {
                score = sharpN
            }
            return (r.time, score, r.image, r.face != nil)
        }.sorted { $0.1 > $1.1 }

        let minGap = max(0.4, duration / Double(maxResults * 3))
        var picked: [Suggestion] = []
        for s in scored where picked.count < maxResults {
            if picked.allSatisfy({ abs($0.time - s.0) >= minGap }) {
                picked.append(Suggestion(time: s.0, score: s.1, thumbnail: UIImage(cgImage: s.2), hasFace: s.3))
            }
        }
        return picked
    }

    /// Điểm chất lượng khuôn mặt tốt nhất trong khung (nil nếu không có mặt).
    private static func faceQuality(_ image: CGImage) -> Double? {
        let request = VNDetectFaceCaptureQualityRequest()
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        try? handler.perform([request])
        let qualities = (request.results ?? []).compactMap { $0.faceCaptureQuality }
        return qualities.max().map { Double($0) }
    }

    /// Độ nét: trung bình cường độ cạnh (ảnh mờ do rung tay → điểm thấp).
    private static func sharpness(_ image: CGImage, context: CIContext) -> Double {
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
