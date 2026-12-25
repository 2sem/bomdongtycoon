import XCTest
@testable import GameCore

final class GameSettingsTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        suiteName = "GameSettingsTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        suiteName = nil
        super.tearDown()
    }

    func testDefaultsWhenUnset() {
        let store = GameSettingsStore(defaults: defaults)
        XCTAssertTrue(store.isSfxEnabled)
        XCTAssertEqual(store.sfxVolume, GameSettings.defaultSfxVolume, accuracy: 0.001)
        XCTAssertTrue(store.isBgmEnabled)
        XCTAssertEqual(store.bgmVolume, GameSettings.defaultBgmVolume, accuracy: 0.001)
        XCTAssertEqual(store.bgmTrack, .spring)
        XCTAssertTrue(store.isHapticsEnabled)
    }

    func testIndependentTogglesPersistAcrossInstances() {
        let writer = GameSettingsStore(defaults: defaults)
        writer.isSfxEnabled = false
        writer.isBgmEnabled = true
        writer.isHapticsEnabled = false
        writer.sfxVolume = 0.4
        writer.bgmVolume = 0.85
        writer.bgmTrack = .market

        let reader = GameSettingsStore(defaults: defaults)
        XCTAssertFalse(reader.isSfxEnabled)
        XCTAssertTrue(reader.isBgmEnabled)
        XCTAssertFalse(reader.isHapticsEnabled)
        XCTAssertEqual(reader.sfxVolume, 0.4, accuracy: 0.001)
        XCTAssertEqual(reader.bgmVolume, 0.85, accuracy: 0.001)
        XCTAssertEqual(reader.bgmTrack, .market)
    }

    func testVolumeClampingAndEffectiveVolume() {
        let store = GameSettingsStore(defaults: defaults)
        store.sfxVolume = 2.5
        XCTAssertEqual(store.sfxVolume, 1.0, accuracy: 0.001)
        store.bgmVolume = -0.3
        XCTAssertEqual(store.bgmVolume, 0.0, accuracy: 0.001)

        store.sfxVolume = 0.75
        store.isSfxEnabled = false
        XCTAssertEqual(store.effectiveSfxVolume, 0, accuracy: 0.001)

        store.isSfxEnabled = true
        XCTAssertEqual(store.effectiveSfxVolume, 0.75, accuracy: 0.001)

        store.bgmVolume = 0.5
        store.isBgmEnabled = false
        XCTAssertEqual(store.effectiveBgmVolume, 0, accuracy: 0.001)

        store.isBgmEnabled = true
        XCTAssertEqual(store.effectiveBgmVolume, 0.5, accuracy: 0.001)
    }

    func testInvalidTrackFallsBackToDefault() {
        defaults.set(99, forKey: GameSettings.bgmTrackKey)
        let store = GameSettingsStore(defaults: defaults)
        XCTAssertEqual(store.bgmTrack, .spring)
    }

    func testNonFiniteVolumeClampsToZero() {
        XCTAssertEqual(GameSettings.clampedVolume(.nan), 0)
        XCTAssertEqual(GameSettings.clampedVolume(.infinity), 0)
    }
}
