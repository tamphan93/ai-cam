import XCTest
@testable import GlowCam

final class PresetStoreTests: XCTestCase {
    private func makeDefaults() -> UserDefaults {
        let name = "test.presets.\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name)!
        d.removePersistentDomain(forName: name)
        return d
    }

    func testBuiltInsAreUniqueAndFirstIsOff() {
        let ids = BeautyPreset.builtIns.map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count)
        XCTAssertEqual(BeautyPreset.builtIns.first?.settings, .off)
        XCTAssertTrue(BeautyPreset.builtIns.allSatisfy(\.isBuiltIn))
    }

    func testAddPersistsAndReloads() {
        let d = makeDefaults()
        var s = BeautySettings.off
        s.smoothing = 0.42
        let store = PresetStore(defaults: d, key: "k")
        let p = store.add(name: "  Của tôi  ", settings: s)
        XCTAssertEqual(p.name, "Của tôi")
        let reloaded = PresetStore(defaults: d, key: "k")
        XCTAssertEqual(reloaded.custom, [p])
        XCTAssertEqual(reloaded.matching(s)?.id, p.id)
    }

    func testEmptyNameGetsDefaultAndDeleteWorks() {
        let store = PresetStore(defaults: makeDefaults(), key: "k")
        let p = store.add(name: "   ", settings: .default)
        XCTAssertEqual(p.name, "Mẫu 1")
        store.delete(p)
        XCTAssertTrue(store.custom.isEmpty)
    }

    func testBuiltInCannotBeDeleted() {
        let store = PresetStore(defaults: makeDefaults(), key: "k")
        store.delete(BeautyPreset.builtIns[1])
        XCTAssertEqual(store.all.count, BeautyPreset.builtIns.count)
    }
}
