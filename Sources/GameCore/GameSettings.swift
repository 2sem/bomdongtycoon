import Foundation

/// Persisted audio and feedback settings shared across GameCore, GameUI, and the app target.
public enum GameSettings {
    /// Existing key preserved for backwards compatibility with earlier installs.
    public static let sfxEnabledKey = "settings.soundEnabled"
    public static let sfxVolumeKey = "settings.sfxVolume"
    public static let bgmEnabledKey = "settings.bgmEnabled"
    public static let bgmVolumeKey = "settings.bgmVolume"
    public static let bgmTrackKey = "settings.bgmTrack"
    public static let hapticsEnabledKey = "settings.hapticsEnabled"

    public static let defaultSfxEnabled = true
    public static let defaultSfxVolume: Double = 1.0
    public static let defaultBgmEnabled = true
    public static let defaultBgmVolume: Double = 0.65
    public static let defaultBgmTrack: BGMTrack = .spring
    public static let defaultHapticsEnabled = true

    public static func clampedVolume(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return min(1, max(0, value))
    }
}

public enum BGMTrack: Int, CaseIterable, Identifiable, Sendable {
    case spring = 0
    case market = 1

    public var id: Int { rawValue }

    public var resourceName: String {
        switch self {
        case .spring: "bgm_spring"
        case .market: "bgm_market"
        }
    }

    public var titleKey: String {
        switch self {
        case .spring: "dot.settings.bgm.track.spring"
        case .market: "dot.settings.bgm.track.market"
        }
    }
}

/// UserDefaults-backed accessor for audio and haptic preferences.
public struct GameSettingsStore {
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var isSfxEnabled: Bool {
        get { defaults.object(forKey: GameSettings.sfxEnabledKey) as? Bool ?? GameSettings.defaultSfxEnabled }
        nonmutating set { defaults.set(newValue, forKey: GameSettings.sfxEnabledKey) }
    }

    public var sfxVolume: Double {
        get {
            guard let number = defaults.object(forKey: GameSettings.sfxVolumeKey) as? NSNumber else {
                return GameSettings.defaultSfxVolume
            }
            return GameSettings.clampedVolume(number.doubleValue)
        }
        nonmutating set { defaults.set(GameSettings.clampedVolume(newValue), forKey: GameSettings.sfxVolumeKey) }
    }

    public var isBgmEnabled: Bool {
        get { defaults.object(forKey: GameSettings.bgmEnabledKey) as? Bool ?? GameSettings.defaultBgmEnabled }
        nonmutating set { defaults.set(newValue, forKey: GameSettings.bgmEnabledKey) }
    }

    public var bgmVolume: Double {
        get {
            guard let number = defaults.object(forKey: GameSettings.bgmVolumeKey) as? NSNumber else {
                return GameSettings.defaultBgmVolume
            }
            return GameSettings.clampedVolume(number.doubleValue)
        }
        nonmutating set { defaults.set(GameSettings.clampedVolume(newValue), forKey: GameSettings.bgmVolumeKey) }
    }

    public var bgmTrack: BGMTrack {
        get {
            guard let number = defaults.object(forKey: GameSettings.bgmTrackKey) as? NSNumber,
                  let track = BGMTrack(rawValue: number.intValue) else {
                return GameSettings.defaultBgmTrack
            }
            return track
        }
        nonmutating set { defaults.set(newValue.rawValue, forKey: GameSettings.bgmTrackKey) }
    }

    public var isHapticsEnabled: Bool {
        get { defaults.object(forKey: GameSettings.hapticsEnabledKey) as? Bool ?? GameSettings.defaultHapticsEnabled }
        nonmutating set { defaults.set(newValue, forKey: GameSettings.hapticsEnabledKey) }
    }

    public var effectiveSfxVolume: Float {
        isSfxEnabled ? Float(sfxVolume) : 0
    }

    public var effectiveBgmVolume: Float {
        isBgmEnabled ? Float(bgmVolume) : 0
    }
}
