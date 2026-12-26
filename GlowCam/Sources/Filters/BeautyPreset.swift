import Foundation
import Observation

/// Bộ thông số làm đẹp có tên (mẫu dựng sẵn hoặc do người dùng lưu).
struct BeautyPreset: Identifiable, Codable, Equatable {
    var id = UUID()
    var name: String
    var settings: BeautySettings
    var isBuiltIn = false

    static let builtIns: [BeautyPreset] = {
        var natural = BeautySettings.off
        natural.smoothing = 0.35; natural.whitening = 0.2; natural.rosy = 0.15; natural.sharpen = 0.15
        natural.filter = .natural; natural.filterIntensity = 0.5

        var sweet = BeautySettings.off
        sweet.smoothing = 0.6; sweet.whitening = 0.4; sweet.rosy = 0.35; sweet.slim = 0.25; sweet.bigEyes = 0.25
        sweet.lipstick = 0.35; sweet.lipColor = .rose; sweet.blush = 0.35
        sweet.filter = .pink; sweet.filterIntensity = 0.6

        var idol = BeautySettings.off
        idol.smoothing = 0.75; idol.whitening = 0.5; idol.rosy = 0.25; idol.slim = 0.45; idol.bigEyes = 0.4
        idol.lipstick = 0.5; idol.lipColor = .coral; idol.blush = 0.25; idol.sharpen = 0.2
        idol.filter = .fresh; idol.filterIntensity = 0.7

        var clear = BeautySettings.off
        clear.smoothing = 0.45; clear.whitening = 0.35; clear.sharpen = 0.3
        clear.filter = .cool; clear.filterIntensity = 0.5

        func make(_ n: String, _ s: BeautySettings, _ i: Int) -> BeautyPreset {
            // id cố định để SwiftUI nhận diện ổn định giữa các lần mở app
            BeautyPreset(id: UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", i))!,
                         name: n, settings: s, isBuiltIn: true)
        }
        return [make("Không", .off, 1), make("Tự nhiên", natural, 2), make("Ngọt ngào", sweet, 3),
                make("Idol", idol, 4), make("Trong veo", clear, 5)]
    }()
}

/// Lưu các mẫu người dùng tự tạo.
@Observable
final class PresetStore {
    static let shared = PresetStore()

    private(set) var custom: [BeautyPreset] = []
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let key: String

    init(defaults: UserDefaults = .standard, key: String = "glowcam.customPresets") {
        self.defaults = defaults
        self.key = key
        if let data = defaults.data(forKey: key),
           let list = try? JSONDecoder().decode([BeautyPreset].self, from: data) {
            custom = list
        }
    }

    var all: [BeautyPreset] { BeautyPreset.builtIns + custom }

    @discardableResult
    func add(name: String, settings: BeautySettings) -> BeautyPreset {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let preset = BeautyPreset(name: trimmed.isEmpty ? "Mẫu \(custom.count + 1)" : String(trimmed.prefix(20)),
                                  settings: settings)
        custom.append(preset)
        persist()
        return preset
    }

    func delete(_ preset: BeautyPreset) {
        guard !preset.isBuiltIn else { return }
        custom.removeAll { $0.id == preset.id }
        persist()
    }

    /// Mẫu đang khớp với thông số hiện tại (nếu có).
    func matching(_ settings: BeautySettings) -> BeautyPreset? {
        all.first { $0.settings == settings }
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(custom) { defaults.set(data, forKey: key) }
    }
}
