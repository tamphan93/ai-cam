import Foundation

/// Logic chấm điểm / chọn khung đẹp – tách riêng (không phụ thuộc UIKit) để unit test.
enum FrameRanking {
    struct Sample: Equatable {
        let time: Double
        /// Chất lượng khuôn mặt tốt nhất 0...1 (nil nếu không có mặt).
        let faceQuality: Double?
        /// Độ nét thô (chưa chuẩn hoá).
        let sharpness: Double
    }

    struct Ranked: Equatable {
        let index: Int       // vị trí trong mảng samples đầu vào
        let time: Double
        let score: Double    // 0...1
        let hasFace: Bool
    }

    /// Điểm từng mẫu. Nếu video có người, khung không thấy mặt bị trừ điểm mạnh.
    static func scores(for samples: [Sample]) -> [Double] {
        guard !samples.isEmpty else { return [] }
        let maxSharp = max(samples.map(\.sharpness).max() ?? 0, 0.0001)
        let anyFace = samples.contains { $0.faceQuality != nil }
        return samples.map { s in
            let sharp = min(max(s.sharpness / maxSharp, 0), 1)
            guard anyFace else { return sharp }
            if let q = s.faceQuality {
                return 0.7 * min(max(q, 0), 1) + 0.3 * sharp
            }
            return 0.25 * sharp
        }
    }

    /// Chọn tối đa `maxResults` khung điểm cao nhất, cách nhau ít nhất `minGap` giây.
    /// Kết quả sắp theo điểm giảm dần.
    static func select(_ samples: [Sample], maxResults: Int, minGap: Double) -> [Ranked] {
        let sc = scores(for: samples)
        let order = sc.indices.sorted { sc[$0] > sc[$1] }
        var picked: [Ranked] = []
        for i in order where picked.count < maxResults {
            let t = samples[i].time
            if picked.allSatisfy({ abs($0.time - t) >= minGap }) {
                picked.append(Ranked(index: i, time: t, score: sc[i], hasFace: samples[i].faceQuality != nil))
            }
        }
        return picked
    }

    /// Khoảng cách tối thiểu giữa 2 khung gợi ý, theo độ dài video.
    static func minGap(duration: Double, maxResults: Int) -> Double {
        max(0.4, duration / Double(max(maxResults, 1) * 3))
    }

    /// Số mẫu cần lấy: 4 mẫu/giây, trong khoảng 8...48.
    static func sampleCount(duration: Double) -> Int {
        max(8, min(48, Int(duration * 4)))
    }

    /// `count` khung liên tiếp từ `start`, mỗi khung cách `stride` khung hình, không vượt quá `duration`.
    static func burstTimes(start: Double, count: Int, frameRate: Double, stride: Int, duration: Double) -> [Double] {
        guard count > 0, frameRate > 0, duration > 0 else { return [] }
        let step = Double(max(stride, 1)) / frameRate
        let lastStart = max(0, duration - step * Double(count - 1) - 0.001)
        let s = min(max(start, 0), lastStart)
        return (0..<count).map { min(s + Double($0) * step, duration) }
    }

    /// Mốc thời gian quanh `center` trong ±`window` giây, theo từng khung hình
    /// (giãn ra nếu vượt `maxSamples`), giới hạn trong [0, duration].
    static func windowTimes(center: Double, window: Double, frameRate: Double,
                            duration: Double, maxSamples: Int = 31) -> [Double] {
        guard frameRate > 0, duration > 0, maxSamples > 0 else { return [] }
        let lo = max(0, center - window), hi = min(duration, center + window)
        guard hi > lo else { return [min(max(center, 0), duration)] }
        let frames = Int(((hi - lo) * frameRate).rounded(.down)) + 1
        let stride = max(1, Int((Double(frames) / Double(maxSamples)).rounded(.up)))
        return Swift.stride(from: 0, to: frames, by: stride).map { lo + Double($0) / frameRate }
    }

    /// Các mốc thời gian chia đều (lấy giữa mỗi đoạn).
    static func evenlySpacedTimes(duration: Double, count: Int) -> [Double] {
        guard duration > 0, count > 0 else { return [] }
        return (0..<count).map { duration * (Double($0) + 0.5) / Double(count) }
    }
}
