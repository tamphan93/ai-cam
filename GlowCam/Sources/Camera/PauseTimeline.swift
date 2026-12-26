import CoreMedia

/// Dồn thời gian khi tạm dừng quay: khung sau khi tiếp tục nối liền khung trước khi dừng.
struct PauseTimeline {
    let frameDuration: CMTime
    private(set) var offset: CMTime = .zero
    private(set) var isPaused = false
    private var awaitingResume = false
    private var lastVideo: CMTime?

    init(fps: Int) {
        frameDuration = CMTime(value: 1, timescale: CMTimeScale(max(fps, 1)))
    }

    mutating func pause() {
        isPaused = true
    }

    mutating func resume() {
        guard isPaused else { return }
        isPaused = false
        awaitingResume = lastVideo != nil
    }

    /// Thời điểm khung hình trên dòng thời gian file; nil = bỏ khung (đang dừng).
    mutating func videoTime(_ t: CMTime) -> CMTime? {
        if isPaused { return nil }
        if awaitingResume, let last = lastVideo {
            // adjusted(t) = adjusted(last) + frameDuration
            offset = offset + (t - last - frameDuration)
            awaitingResume = false
        }
        lastVideo = t
        return t - offset
    }

    /// Thời điểm mẫu âm thanh; nil = bỏ (đang dừng hoặc chưa có khung hình sau khi tiếp tục).
    func audioTime(_ t: CMTime) -> CMTime? {
        if isPaused || awaitingResume { return nil }
        return t - offset
    }
}
