import AVFoundation
import GameCore

/// Plays bundled `.wav` SFX and looping chiptune BGM. `.ambient` keeps the hardware silent switch
/// and other apps' audio in charge.
@MainActor
final class DotSound {
    static let shared = DotSound()

    enum Effect: String, CaseIterable {
        case tap = "sfx_tap"
        case plant = "sfx_plant"
        case harvest = "sfx_harvest"
        case golden = "sfx_golden"
        case cookDone = "sfx_cook_done"
        case coin = "sfx_coin"
        case purchase = "sfx_purchase"
        case error = "sfx_error"
        case feverStart = "sfx_fever_start"
        case missionDone = "sfx_mission_done"
        case rainStart = "sfx_rain_start"
        case snowStart = "sfx_snow_start"
        case leavesStart = "sfx_leaves_start"
        case petalsStart = "sfx_petals_start"
    }

    static let enabledKey = GameSettings.sfxEnabledKey

    private let settings = GameSettingsStore()
    private var pools: [Effect: [AVAudioPlayer]] = [:]
    private static let voicesPerEffect = 3

    private var bgmPlayer: AVAudioPlayer?
    private var loadedTrack: BGMTrack?
    private var isAppActive = true
    private var isAdActive = false
    private var isInterrupted = false
    private var observers: [NSObjectProtocol] = []

    var isEnabled: Bool {
        get { settings.isSfxEnabled }
        set { settings.isSfxEnabled = newValue }
    }

    var sfxVolume: Double {
        get { settings.sfxVolume }
        set { settings.sfxVolume = newValue }
    }

    var isBgmEnabled: Bool {
        get { settings.isBgmEnabled }
        set {
            settings.isBgmEnabled = newValue
            syncBgm()
        }
    }

    var bgmVolume: Double {
        get { settings.bgmVolume }
        set {
            settings.bgmVolume = newValue
            syncBgm()
        }
    }

    var bgmTrack: BGMTrack {
        get { settings.bgmTrack }
        set {
            settings.bgmTrack = newValue
            syncBgm()
        }
    }

    private init() {
        // Activating the session can block on cold launch; configure off-main, then start BGM if active.
        DispatchQueue.global(qos: .utility).async {
            let session = AVAudioSession.sharedInstance()
            try? session.setCategory(.ambient, mode: .default)
            try? session.setActive(true)
            Task { @MainActor in
                DotSound.shared.syncBgm()
            }
        }

        let center = NotificationCenter.default
        observers.append(center.addObserver(
            forName: UserDefaults.didChangeNotification,
            object: UserDefaults.standard,
            queue: .main
        ) { _ in
            Task { @MainActor in
                DotSound.shared.syncBgm()
            }
        })
        observers.append(center.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { note in
            let typeRaw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            let type = typeRaw.flatMap(AVAudioSession.InterruptionType.init(rawValue:))
            Task { @MainActor in
                switch type {
                case .began:
                    DotSound.shared.isInterrupted = true
                    DotSound.shared.syncBgm()
                case .ended:
                    DotSound.shared.isInterrupted = false
                    DotSound.shared.syncBgm()
                default:
                    break
                }
            }
        })
    }

    // MARK: - Lifecycle & Ad Ducking

    /// Pauses BGM on `.inactive`/`.background` and resumes on `.active`.
    func setAppActive(_ active: Bool) {
        guard isAppActive != active else { return }
        isAppActive = active
        syncBgm()
    }

    /// Pauses BGM while a full-screen ad is presented and resumes once dismissed.
    func setAdActive(_ active: Bool) {
        guard isAdActive != active else { return }
        isAdActive = active
        syncBgm()
    }

    // MARK: - SFX

    /// `volume` below 1 is for cues that should not startle, like the golden-crop chime that
    /// plays on its own rather than from a tap. `rate` shifts pitch and speed together (1 = as
    /// recorded): a run of taps climbs it so the player hears the hurry building.
    func play(_ effect: Effect, volume: Float = 1, rate: Float = 1) {
        let master = settings.effectiveSfxVolume
        guard master > 0 else { return }
        let pool = pools[effect] ?? makePool(effect)
        guard let player = pool.first(where: { !$0.isPlaying }) ?? pool.first else { return }
        player.currentTime = 0
        player.volume = volume * master
        player.rate = rate
        player.play()
    }

    private func makePool(_ effect: Effect) -> [AVAudioPlayer] {
        guard let url = Bundle.main.url(forResource: effect.rawValue, withExtension: "wav") else {
            pools[effect] = []
            return []
        }
        let players = (0..<Self.voicesPerEffect).compactMap { _ -> AVAudioPlayer? in
            let player = try? AVAudioPlayer(contentsOf: url)
            player?.enableRate = true
            player?.prepareToPlay()
            return player
        }
        pools[effect] = players
        return players
    }

    // MARK: - BGM

    func syncBgm() {
        let desiredTrack = settings.bgmTrack
        let volume = settings.effectiveBgmVolume
        let shouldPlay = isAppActive && !isAdActive && !isInterrupted && volume > 0

        if !shouldPlay {
            bgmPlayer?.pause()
            return
        }

        if loadedTrack != desiredTrack || bgmPlayer == nil {
            bgmPlayer?.stop()
            bgmPlayer = makeBgmPlayer(desiredTrack)
            loadedTrack = desiredTrack
        }

        guard let player = bgmPlayer else { return }
        player.volume = volume
        if !player.isPlaying {
            player.play()
        }
    }

    private func makeBgmPlayer(_ track: BGMTrack) -> AVAudioPlayer? {
        guard let url = Bundle.main.url(forResource: track.resourceName, withExtension: "wav"),
              let player = try? AVAudioPlayer(contentsOf: url) else {
            return nil
        }
        player.numberOfLoops = -1
        player.prepareToPlay()
        return player
    }
}
