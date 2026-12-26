import AVFoundation

enum VideoTrimmer {
    enum TrimError: LocalizedError {
        case noVideoTrack, exportFailed(String)
        var errorDescription: String? {
            switch self {
            case .noVideoTrack: return "Video không có hình."
            case .exportFailed(let m): return "Xuất video thất bại: \(m)"
            }
        }
    }

    /// Đoạn cắt hợp lệ (ít nhất 0.3s, nằm trong video).
    static func timeRange(start: Double, end: Double, duration: Double) -> CMTimeRange {
        let s = min(max(start, 0), max(duration - 0.3, 0))
        let e = min(max(end, s + 0.3), duration)
        return CMTimeRange(start: CMTime(seconds: s, preferredTimescale: 600),
                           end: CMTime(seconds: e, preferredTimescale: 600))
    }

    /// Tốc độ phát hỗ trợ.
    static let speeds: [Double] = [0.5, 1, 1.5, 2]

    /// Độ dài sau khi đổi tốc độ.
    static func outputDuration(_ range: CMTimeRange, speed: Double) -> Double {
        range.duration.seconds / max(speed, 0.1)
    }

    /// Cắt video (tuỳ chọn bỏ tiếng, đổi tốc độ), xuất ra file .mov tạm.
    static func trim(url: URL, start: Double, end: Double, mute: Bool, speed: Double = 1) async throws -> URL {
        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration).seconds
        let range = timeRange(start: start, end: end, duration: duration)

        let composition = AVMutableComposition()
        guard let srcVideo = try await asset.loadTracks(withMediaType: .video).first,
              let dstVideo = composition.addMutableTrack(withMediaType: .video,
                                                         preferredTrackID: kCMPersistentTrackID_Invalid)
        else { throw TrimError.noVideoTrack }
        try dstVideo.insertTimeRange(range, of: srcVideo, at: .zero)
        dstVideo.preferredTransform = try await srcVideo.load(.preferredTransform)

        if !mute, let srcAudio = try await asset.loadTracks(withMediaType: .audio).first,
           let dstAudio = composition.addMutableTrack(withMediaType: .audio,
                                                      preferredTrackID: kCMPersistentTrackID_Invalid) {
            try dstAudio.insertTimeRange(range, of: srcAudio, at: .zero)
        }

        if abs(speed - 1) > 0.01 {
            // Quay chậm / tua nhanh: co giãn toàn bộ dòng thời gian (cả hình lẫn tiếng)
            let whole = CMTimeRange(start: .zero, duration: range.duration)
            composition.scaleTimeRange(whole, toDuration: CMTime(seconds: outputDuration(range, speed: speed),
                                                                 preferredTimescale: 600))
        }

        let out = FileManager.default.temporaryDirectory.appendingPathComponent("GlowCam-trim-\(UUID().uuidString).mov")
        guard let session = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHighestQuality) else {
            throw TrimError.exportFailed("không tạo được phiên xuất")
        }
        session.outputURL = out
        session.outputFileType = .mov
        session.audioTimePitchAlgorithm = .spectral   // giữ cao độ giọng khi đổi tốc độ
        await session.export()
        guard session.status == .completed else {
            throw TrimError.exportFailed(session.error?.localizedDescription ?? "không rõ lỗi")
        }
        return out
    }
}
