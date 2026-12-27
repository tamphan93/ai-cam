import CoreImage

/// Quyết định khi nào "cười để chụp" kích hoạt (thuần – có test).
struct SmileTrigger {
    var required = 2              // số lần kiểm tra liên tiếp thấy cười
    var cooldown: Double = 3      // giây giữa 2 lần chụp
    private var streak = 0
    private var lastFire = -Double.infinity

    init(required: Int = 2, cooldown: Double = 3) {
        self.required = required
        self.cooldown = cooldown
    }

    mutating func update(smiling: Bool, now: Double) -> Bool {
        streak = smiling ? streak + 1 : 0
        guard streak >= required, now - lastFire >= cooldown else { return false }
        lastFire = now
        streak = 0
        return true
    }
}

/// Phát hiện nụ cười bằng CIDetector, chạy thưa (4 lần/giây) trên ảnh thu nhỏ.
final class SmileDetector {
    static let interval: Double = 0.25
    private let detector = CIDetector(ofType: CIDetectorTypeFace, context: nil,
                                      options: [CIDetectorAccuracy: CIDetectorAccuracyLow,
                                                CIDetectorTracking: true])
    private var lastCheck = -Double.infinity
    private var trigger = SmileTrigger()

    func reset() {
        trigger = SmileTrigger()
        lastCheck = -.infinity
    }

    /// true khi nên chụp.
    func process(_ image: CIImage, now: Double) -> Bool {
        guard now - lastCheck >= Self.interval, let detector else { return false }
        lastCheck = now
        let scale = min(1, 480 / max(image.extent.width, 1))
        let small = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let smiling = detector.features(in: small, options: [CIDetectorSmile: true, CIDetectorImageOrientation: 1])
            .compactMap { $0 as? CIFaceFeature }
            .contains { $0.hasSmile }
        return trigger.update(smiling: smiling, now: now)
    }
}
