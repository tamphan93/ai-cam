import AVFoundation
import Observation
import UIKit

struct PickedFrame: Identifiable {
    let id = UUID()
    let image: UIImage
    let time: Double
}

@MainActor
@Observable
final class FramePickerModel {
    let url: URL
    let player: AVPlayer
    private let asset: AVURLAsset

    var duration: Double = 0
    var currentTime: Double = 0
    var frameRate: Double = 30
    var isPlaying = false
    var isScrubbing = false
    var thumbnails: [UIImage] = []
    var picked: [PickedFrame] = []
    var suggestions: [FrameExtractor.Suggestion] = []
    var isAnalyzing = false
    var analyzeProgress: Double = 0
    var isCapturing = false
    var batchProgress: Double?          // đang tách nhiều khung
    var isSearchingSharp = false
    var toast: String?

    @ObservationIgnored private var timeObserver: Any?
    @ObservationIgnored private var analyzeTask: Task<Void, Never>?

    init(url: URL) {
        self.url = url
        asset = AVURLAsset(url: url)
        player = AVPlayer(playerItem: AVPlayerItem(asset: asset))
        player.actionAtItemEnd = .pause
    }

    var frameIndex: Int { Int((currentTime * frameRate).rounded()) }

    func load() async {
        if let d = try? await asset.load(.duration) { duration = d.seconds }
        if let track = try? await asset.loadTracks(withMediaType: .video).first,
           let fps = try? await track.load(.nominalFrameRate), fps > 0 {
            frameRate = Double(fps)
        }
        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(value: 1, timescale: 30), queue: .main
        ) { [weak self] time in
            MainActor.assumeIsolated {
                guard let self, !self.isScrubbing else { return }
                self.currentTime = time.seconds
                if self.isPlaying, self.player.rate == 0 { self.isPlaying = false }
            }
        }
        thumbnails = await FrameExtractor.thumbnails(from: asset, duration: duration, count: 12)
    }

    func teardown() {
        analyzeTask?.cancel()
        player.pause()
        if let timeObserver { player.removeTimeObserver(timeObserver) }
        timeObserver = nil
    }

    // MARK: Phát / tua

    func togglePlay() {
        if isPlaying {
            player.pause()
            isPlaying = false
        } else {
            if currentTime >= duration - 0.05 { seek(to: 0) }
            player.play()
            isPlaying = true
        }
    }

    /// Tua chính xác tới từng khung (tolerance = 0).
    func seek(to seconds: Double) {
        let t = min(max(seconds, 0), duration)
        currentTime = t
        player.seek(to: CMTime(seconds: t, preferredTimescale: 600),
                    toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func step(frames: Int) {
        if isPlaying { togglePlay() }
        seek(to: currentTime + Double(frames) / frameRate)
    }

    // MARK: Lấy ảnh

    func captureCurrentFrame() async {
        if isPlaying { togglePlay() }
        isCapturing = true
        defer { isCapturing = false }
        do {
            let (image, actual) = try await FrameExtractor.frame(from: asset, at: currentTime)
            picked.append(PickedFrame(image: image, time: actual))
            showToast("Đã lấy khung \(TimeFormat.precise(actual))")
        } catch {
            showToast("Không lấy được khung hình")
        }
    }

    func capture(at time: Double) async {
        seek(to: time)
        await captureCurrentFrame()
    }

    /// Nhảy tới khung nét / mặt đẹp nhất trong ±0.5s quanh vị trí hiện tại.
    func snapToSharpest() async {
        guard !isSearchingSharp else { return }
        if isPlaying { togglePlay() }
        isSearchingSharp = true
        defer { isSearchingSharp = false }
        let url = self.url, center = currentTime, fps = frameRate, d = duration
        let best = await Task.detached(priority: .userInitiated) {
            await FrameExtractor.bestNearby(url: url, center: center, frameRate: fps, duration: d)
        }.value
        guard let best else { showToast("Không tìm được khung tốt hơn"); return }
        seek(to: best)
        let delta = best - center
        showToast(abs(delta) < 0.5 / fps ? "Khung hiện tại đã nét nhất"
                                         : String(format: "Đã chuyển tới khung nét nhất (%+.2fs)", delta))
    }

    /// Tách `count` khung chia đều cả video.
    func extractEvenly(count: Int) async {
        await extractBatch(FrameRanking.evenlySpacedTimes(duration: duration, count: count))
    }

    /// Chụp liên tục: `count` khung kể từ vị trí hiện tại, cách nhau `stride` khung hình.
    func extractBurst(count: Int, stride: Int) async {
        await extractBatch(FrameRanking.burstTimes(start: currentTime, count: count, frameRate: frameRate,
                                                   stride: stride, duration: duration))
    }

    private func extractBatch(_ times: [Double]) async {
        guard !times.isEmpty, batchProgress == nil else { return }
        if isPlaying { togglePlay() }
        batchProgress = 0
        let frames = await FrameExtractor.frames(from: asset, at: times) { p in
            Task { @MainActor [weak self] in self?.batchProgress = p }
        }
        picked.append(contentsOf: frames.map { PickedFrame(image: $0.0, time: $0.1) })
        batchProgress = nil
        showToast("Đã tách \(frames.count) khung")
    }

    func removeAll() {
        picked.removeAll()
    }

    func remove(_ frame: PickedFrame) {
        picked.removeAll { $0.id == frame.id }
    }

    func saveAllPicked() async {
        guard !picked.isEmpty else { return }
        do {
            for frame in picked { try await PhotoLibrary.save(image: frame.image) }
            showToast("Đã lưu \(picked.count) ảnh vào thư viện")
        } catch {
            showToast(error.localizedDescription)
        }
    }

    func saveVideo() async {
        do {
            try await PhotoLibrary.saveVideo(at: url)
            showToast("Đã lưu video vào thư viện")
        } catch {
            showToast(error.localizedDescription)
        }
    }

    // MARK: Gợi ý khung đẹp (AI)

    func analyze() {
        guard !isAnalyzing else { return }
        isAnalyzing = true
        analyzeProgress = 0
        suggestions = []
        let url = self.url
        analyzeTask = Task {
            let result = await Task.detached(priority: .userInitiated) {
                await FrameExtractor.suggestBestFrames(url: url) { p in
                    Task { @MainActor [weak self] in self?.analyzeProgress = p }
                }
            }.value
            suggestions = result
            isAnalyzing = false
            if result.isEmpty { showToast("Không tìm được khung phù hợp") }
        }
    }

    private func showToast(_ text: String) {
        toast = text
        Task {
            try? await Task.sleep(for: .seconds(2))
            if toast == text { toast = nil }
        }
    }
}
