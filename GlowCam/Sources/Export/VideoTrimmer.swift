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

    /// Cắt video (tuỳ chọn bỏ tiếng), xuất ra file .mov tạm.
    static func trim(url: URL, start: Double, end: Double, mute: Bool) async throws -> URL {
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

        let out = FileManager.default.temporaryDirectory.appendingPathComponent("GlowCam-trim-\(UUID().uuidString).mov")
        guard let session = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHighestQuality) else {
            throw TrimError.exportFailed("không tạo được phiên xuất")
        }
        session.outputURL = out
        session.outputFileType = .mov
        await session.export()
        guard session.status == .completed else {
            throw TrimError.exportFailed(session.error?.localizedDescription ?? "không rõ lỗi")
        }
        return out
    }
}
