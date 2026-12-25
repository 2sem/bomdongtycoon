import Foundation

public struct PlayerProgress: Codable {
    public var isFirstLaunch: Bool = true
    public var isShopNameSet: Bool = false
    public var shopName: String = "봄동 가게"
    public var lastActiveDate: Date? = nil
    public var totalEarned: Double = 0
    public var earningRate: Double = 0     // coins/s rolling average, updated every 5s
    public var rating: Double = 3.0
    public var totalServed: Int = 0
    public var totalFailed: Int = 0

    // MARK: Prestige and stats
    // `legacyMultiplier` is derived from `prestigeCount` (`PrestigeSystem`), never stored.
    // Lifetime totals above only ever grow; "this run" is the total minus its `runBaseline*`, which
    // `GameStore.startNewRun` sets to the totals at the moment of the reset.
    public var prestigeCount: Int = 0
    public var totalPlaySeconds: TimeInterval = 0
    public var runBaselinePlaySeconds: TimeInterval = 0
    public var runBaselineEarned: Double = 0
    public var runBaselineServed: Int = 0
    public var runBaselineFailed: Int = 0
    /// Highest rating ever reached. Read through `highestRating`: saves from before this field
    /// carry only the live `rating`.
    public var bestRating: Double = 0
    public var fastestRunSeconds: TimeInterval? = nil
    public var hasSeenPrestigeIntro: Bool = false
    // Lifetime stats, kept across a new spring.
    public var totalGourmetServed: Int = 0
    public var totalGoldenHarvested: Int = 0
    public var totalFevers: Int = 0
    public var totalTipsCollected: Int = 0
    public var totalWagesPaid: Double = 0
    /// The last day (`DayCycle.dayIndex`) whose wages were settled. A save from before wages starts
    /// at its current day, so nobody is back-charged for the play time already behind it.
    public var lastWageDay: Int = 0
    /// `totalPlaySeconds` at the last grand reopening; nil when there has been none this run.
    public var lastRenewalPlaySeconds: TimeInterval? = nil
    /// `totalPlaySeconds` at which the renovation rush / the flyer part-timer's shift ends; nil when none.
    public var rushEndsAtPlaySeconds: TimeInterval? = nil
    public var partTimerEndsAtPlaySeconds: TimeInterval? = nil
    /// Active play sessions (cold launch + returns from background).
    public var sessionCount: Int = 0
    /// App version (`CFBundleShortVersionString`) for which a review prompt was last requested.
    public var lastReviewPromptVersion: String? = nil

    public init() {}

    public var highestRating: Double { max(bestRating, rating) }
    public var runPlaySeconds: TimeInterval { max(0, totalPlaySeconds - runBaselinePlaySeconds) }
    public var runEarned: Double { max(0, totalEarned - runBaselineEarned) }
    public var runServed: Int { max(0, totalServed - runBaselineServed) }
    public var runFailed: Int { max(0, totalFailed - runBaselineFailed) }

    /// Every key is optional: a field added in a later release must not make older saves fail to decode.
    public init(from decoder: Decoder) throws {
        let d = PlayerProgress()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        isFirstLaunch   = c.decodeOrDefault(.isFirstLaunch, d.isFirstLaunch)
        isShopNameSet   = c.decodeOrDefault(.isShopNameSet, d.isShopNameSet)
        shopName        = c.decodeOrDefault(.shopName, d.shopName)
        lastActiveDate  = c.decodeOrNil(Date.self, forKey: .lastActiveDate)
        totalEarned     = c.decodeOrDefault(.totalEarned, d.totalEarned)
        earningRate     = c.decodeOrDefault(.earningRate, d.earningRate)
        rating          = c.decodeOrDefault(.rating, d.rating)
        totalServed     = c.decodeOrDefault(.totalServed, d.totalServed)
        totalFailed     = c.decodeOrDefault(.totalFailed, d.totalFailed)
        // A hand-edited or corrupt negative would make `prestigeCount + 1` and "this run" read wrong.
        prestigeCount          = max(0, c.decodeOrDefault(.prestigeCount, d.prestigeCount))
        totalPlaySeconds       = c.decodeOrDefault(.totalPlaySeconds, d.totalPlaySeconds)
        runBaselinePlaySeconds = max(0, c.decodeOrDefault(.runBaselinePlaySeconds, d.runBaselinePlaySeconds))
        runBaselineEarned      = max(0, c.decodeOrDefault(.runBaselineEarned, d.runBaselineEarned))
        runBaselineServed      = max(0, c.decodeOrDefault(.runBaselineServed, d.runBaselineServed))
        runBaselineFailed      = max(0, c.decodeOrDefault(.runBaselineFailed, d.runBaselineFailed))
        bestRating             = c.decodeOrDefault(.bestRating, d.bestRating)
        fastestRunSeconds      = c.decodeOrNil(TimeInterval.self, forKey: .fastestRunSeconds)
        hasSeenPrestigeIntro   = c.decodeOrDefault(.hasSeenPrestigeIntro, d.hasSeenPrestigeIntro)
        totalGourmetServed     = max(0, c.decodeOrDefault(.totalGourmetServed, d.totalGourmetServed))
        totalGoldenHarvested   = max(0, c.decodeOrDefault(.totalGoldenHarvested, d.totalGoldenHarvested))
        totalFevers            = max(0, c.decodeOrDefault(.totalFevers, d.totalFevers))
        totalTipsCollected     = max(0, c.decodeOrDefault(.totalTipsCollected, d.totalTipsCollected))
        totalWagesPaid         = max(0, c.decodeOrDefault(.totalWagesPaid, d.totalWagesPaid))
        lastWageDay            = max(0, c.decodeOrNil(Int.self, forKey: .lastWageDay)
                                    ?? DayCycle.dayIndex(playSeconds: totalPlaySeconds))
        lastRenewalPlaySeconds = c.decodeOrNil(TimeInterval.self, forKey: .lastRenewalPlaySeconds)
        rushEndsAtPlaySeconds = c.decodeOrNil(TimeInterval.self, forKey: .rushEndsAtPlaySeconds)
        partTimerEndsAtPlaySeconds = c.decodeOrNil(TimeInterval.self, forKey: .partTimerEndsAtPlaySeconds)
        sessionCount = max(0, c.decodeOrDefault(.sessionCount, d.sessionCount))
        lastReviewPromptVersion = c.decodeOrNil(String.self, forKey: .lastReviewPromptVersion)
    }
}
