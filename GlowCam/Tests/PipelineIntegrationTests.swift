import AVFoundation
import CoreImage
import ImageIO
import XCTest
@testable import GlowCam

/// Kiểm tra end-to-end: ghi video bằng VideoRecorder → trích khung → gợi ý → cắt → GIF.
final class PipelineIntegrationTests: XCTestCase {
    private let size = CGSize(width: 320, height: 576)
    private let fps: Int32 = 30
    private let frameCount = 45   // 1.5 giây

    /// Ghi video tổng hợp: nền đổi màu theo thời gian + ô vuông di chuyển (có cạnh để đo độ nét).
    private func recordSyntheticVideo() async throws -> URL {
        let context = CIContext()
        let recorder = try VideoRecorder(size: size, context: context, includeAudio: false, codec: .h264, fps: Int(fps))
        for i in 0..<frameCount {
            let t = CGFloat(i) / CGFloat(frameCount)
            let bg = CIImage(color: CIColor(red: t, green: 0.3, blue: 1 - t)).cropped(to: CGRect(origin: .zero, size: size))
            let square = CIImage(color: .white)
                .cropped(to: CGRect(x: 20 + t * 200, y: 200, width: 80, height: 80))
            let frame = square.composited(over: bg)
            var waited = 0
            while !recorder.isReadyForVideo && waited < 200 {
                try await Task.sleep(for: .milliseconds(5)); waited += 1
            }
            recorder.appendVideo(frame, at: CMTime(value: CMTimeValue(i), timescale: fps))
        }
        let url: URL? = await withCheckedContinuation { cont in
            recorder.finish { cont.resume(returning: $0) }
        }
        return try XCTUnwrap(url, "VideoRecorder không ghi được file")
    }

    func testRecordExtractTrimAndGIF() async throws {
        let url = try await recordSyntheticVideo()
        defer { try? FileManager.default.removeItem(at: url) }

        // 1. Video có đúng kích thước và độ dài
        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration).seconds
        XCTAssertEqual(duration, Double(frameCount) / Double(fps), accuracy: 0.1)
        let track = try await XCTUnwrapAsync(try await asset.loadTracks(withMediaType: .video).first)
        let natural = try await track.load(.naturalSize)
        XCTAssertEqual(natural, size)

        // 2. Trích đúng khung, độ phân giải gốc
        let (image, actual) = try await FrameExtractor.frame(from: asset, at: 0.5)
        XCTAssertEqual(image.size, size)
        XCTAssertEqual(actual, 0.5, accuracy: 1.0 / Double(fps) + 0.001)

        // 3. Tách nhiều khung
        let frames = await FrameExtractor.frames(from: asset, at: [0.1, 0.6, 1.2]) { _ in }
        XCTAssertEqual(frames.count, 3)

        // 4. Gợi ý khung đẹp: có kết quả, sắp theo điểm giảm dần
        let suggestions = await FrameExtractor.suggestBestFrames(url: url, maxResults: 4) { _ in }
        XCTAssertFalse(suggestions.isEmpty)
        XCTAssertLessThanOrEqual(suggestions.count, 4)
        XCTAssertEqual(suggestions.map(\.score), suggestions.map(\.score).sorted(by: >))

        // 5. Khung nét nhất quanh 0.7s nằm trong cửa sổ
        if let best = await FrameExtractor.bestNearby(url: url, center: 0.7, frameRate: Double(fps), duration: duration) {
            XCTAssertEqual(best, 0.7, accuracy: 0.55)
        } else {
            XCTFail("bestNearby trả về nil")
        }

        // 6. Cắt video 0.2 → 1.0s
        let trimmed = try await VideoTrimmer.trim(url: url, start: 0.2, end: 1.0, mute: true)
        defer { try? FileManager.default.removeItem(at: trimmed) }
        let trimmedDuration = try await AVURLAsset(url: trimmed).load(.duration).seconds
        XCTAssertEqual(trimmedDuration, 0.8, accuracy: 0.1)

        // 6b. Quay chậm 0.5x: đoạn 0.8s → 1.6s; tua nhanh 2x → 0.4s
        let slow = try await VideoTrimmer.trim(url: url, start: 0.2, end: 1.0, mute: true, speed: 0.5)
        defer { try? FileManager.default.removeItem(at: slow) }
        let slowDuration = try await AVURLAsset(url: slow).load(.duration).seconds
        XCTAssertEqual(slowDuration, 1.6, accuracy: 0.15)
        let fast = try await VideoTrimmer.trim(url: url, start: 0.2, end: 1.0, mute: true, speed: 2)
        defer { try? FileManager.default.removeItem(at: fast) }
        let fastDuration = try await AVURLAsset(url: fast).load(.duration).seconds
        XCTAssertEqual(fastDuration, 0.4, accuracy: 0.1)

        // 7. GIF từ các khung đã tách
        let cgFrames = frames.compactMap { $0.0.cgImage }
        let gif = try XCTUnwrap(GIFEncoder.encode(cgFrames, frameDelay: 0.1))
        let source = try XCTUnwrap(CGImageSourceCreateWithData(gif as CFData, nil))
        XCTAssertEqual(CGImageSourceGetCount(source), 3)
    }

    func testPausedRecordingHasNoGap() async throws {
        let recorder = try VideoRecorder(size: size, context: CIContext(), includeAudio: false, fps: Int(fps))
        let frame = CIImage(color: .gray).cropped(to: CGRect(origin: .zero, size: size))
        func append(_ i: Int) async throws {
            var waited = 0
            while !recorder.isReadyForVideo && waited < 200 { try await Task.sleep(for: .milliseconds(5)); waited += 1 }
            recorder.appendVideo(frame, at: CMTime(value: CMTimeValue(i), timescale: fps))
        }
        for i in 0..<15 { try await append(i) }
        recorder.pause()
        for i in 15..<45 { try await append(i) }       // bị bỏ khi đang dừng
        recorder.resume()
        for i in 60..<75 { try await append(i) }
        let url: URL? = await withCheckedContinuation { cont in recorder.finish { cont.resume(returning: $0) } }
        let file = try XCTUnwrap(url)
        defer { try? FileManager.default.removeItem(at: file) }
        let duration = try await AVURLAsset(url: file).load(.duration).seconds
        XCTAssertEqual(duration, 30.0 / Double(fps), accuracy: 0.1)    // 30 khung, không có khoảng trống
    }

    func testFinishWithoutFramesReturnsNil() async throws {
        let recorder = try VideoRecorder(size: size, context: CIContext(), includeAudio: false)
        let url: URL? = await withCheckedContinuation { cont in recorder.finish { cont.resume(returning: $0) } }
        XCTAssertNil(url)
    }
}

private func XCTUnwrapAsync<T>(_ value: T?, file: StaticString = #filePath, line: UInt = #line) async throws -> T {
    try XCTUnwrap(value, file: file, line: line)
}
