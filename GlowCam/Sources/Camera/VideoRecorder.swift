import AVFoundation
import CoreImage

/// Ghi các khung hình ĐÃ làm đẹp (+ âm thanh) ra file .mov bằng AVAssetWriter.
/// Mọi lời gọi phải từ cùng một hàng đợi (hàng đợi dữ liệu camera).
final class VideoRecorder {
    let url: URL
    private let writer: AVAssetWriter
    private let videoInput: AVAssetWriterInput
    private let audioInput: AVAssetWriterInput?
    private let adaptor: AVAssetWriterInputPixelBufferAdaptor
    private let context: CIContext
    private let size: CGSize
    private let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    private var sessionStarted = false
    private var finishing = false

    init(size: CGSize, context: CIContext, includeAudio: Bool,
         codec: AVVideoCodecType = .h264, fps: Int = 30) throws {
        self.size = size
        self.context = context
        url = FileManager.default.temporaryDirectory
            .appendingPathComponent("GlowCam-\(UUID().uuidString).mov")
        writer = try AVAssetWriter(outputURL: url, fileType: .mov)

        videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: codec,
            AVVideoWidthKey: Int(size.width),
            AVVideoHeightKey: Int(size.height),
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: AppPreferences.bitrate(width: Int(size.width), height: Int(size.height),
                                                                 fps: fps, hevc: codec == .hevc),
                AVVideoExpectedSourceFrameRateKey: fps,
            ],
        ])
        videoInput.expectsMediaDataInRealTime = true
        adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: videoInput, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: Int(size.width),
            kCVPixelBufferHeightKey as String: Int(size.height),
            kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any](),
        ])
        writer.add(videoInput)

        if includeAudio {
            let audio = AVAssetWriterInput(mediaType: .audio, outputSettings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVNumberOfChannelsKey: 1,
                AVSampleRateKey: 44_100,
                AVEncoderBitRateKey: 128_000,
            ])
            audio.expectsMediaDataInRealTime = true
            if writer.canAdd(audio) {
                writer.add(audio)
                audioInput = audio
            } else {
                audioInput = nil
            }
        } else {
            audioInput = nil
        }

        guard writer.startWriting() else {
            throw writer.error ?? NSError(domain: "GlowCam", code: 1)
        }
    }

    /// Encoder sẵn sàng nhận khung (dùng trong test để không rơi khung).
    var isReadyForVideo: Bool { videoInput.isReadyForMoreMediaData }

    func appendVideo(_ image: CIImage, at time: CMTime) {
        guard !finishing else { return }
        if !sessionStarted {
            writer.startSession(atSourceTime: time)
            sessionStarted = true
        }
        guard videoInput.isReadyForMoreMediaData, let pool = adaptor.pixelBufferPool else { return }
        var buffer: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
        guard let buffer else { return }
        context.render(image, to: buffer, bounds: CGRect(origin: .zero, size: size), colorSpace: colorSpace)
        adaptor.append(buffer, withPresentationTime: time)
    }

    func appendAudio(_ sample: CMSampleBuffer) {
        guard sessionStarted, !finishing, let audioInput, audioInput.isReadyForMoreMediaData else { return }
        audioInput.append(sample)
    }

    func finish(_ completion: @escaping (URL?) -> Void) {
        finishing = true
        guard sessionStarted else {
            writer.cancelWriting()
            completion(nil)
            return
        }
        videoInput.markAsFinished()
        audioInput?.markAsFinished()
        writer.finishWriting { [writer, url] in
            completion(writer.status == .completed ? url : nil)
        }
    }
}
