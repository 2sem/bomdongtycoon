import Foundation

public enum MissionKind: String, Codable, CaseIterable {
    case serveCustomers, harvest, earnCoins, cookDishes, triggerFever, serveGourmets
}

public struct Mission: Codable, Equatable, Identifiable {
    /// "<dayKey>-<kind>": stable, and unique because a day never repeats a kind.
    public let id: String
    public let kind: MissionKind
    public let target: Int
    public var progress: Int
    public var isClaimed: Bool
    /// Fixed at roll time so the number shown is the number paid.
    public let reward: Double

    public var isComplete: Bool { progress >= target }

    public init(id: String, kind: MissionKind, target: Int, progress: Int = 0, isClaimed: Bool = false, reward: Double) {
        self.id = id
        self.kind = kind
        self.target = target
        self.progress = progress
        self.isClaimed = isClaimed
        self.reward = reward
    }

    private enum CodingKeys: String, CodingKey { case id, kind, target, progress, isClaimed, reward }

    /// `id`, `kind` and `target` have no sane default, so a mission missing one throws and is
    /// dropped by the lossy array decode.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id        = try c.decode(String.self, forKey: .id)
        kind      = try c.decode(MissionKind.self, forKey: .kind)
        target    = max(1, try c.decode(Int.self, forKey: .target))
        progress  = max(0, c.decodeOrDefault(.progress, 0))
        isClaimed = c.decodeOrDefault(.isClaimed, false)
        reward    = max(0, c.decodeOrDefault(.reward, 100.0))
    }
}

/// Persisted under `SaveBlob.missions`. `dayKey` is yyyymmdd of the local day the missions were rolled for.
public struct MissionState: Codable, Equatable {
    public var dayKey: Int = 0
    public var missions: [Mission] = []
    /// Paid once when every mission of the day is complete; fixed at roll time like a mission reward.
    public var bonusReward: Double = 0
    public var isBonusClaimed: Bool = false
    /// First local dayKey this save rolled missions for; used to defer `triggerFever` to day 2+.
    public var firstDayKey: Int = 0
    /// Optional follow-up mission unlocked after claiming today's daily bonus.
    public var extraMission: Mission? = nil
    /// Wall-clock date when the extra mission becomes free to unlock (watching an ad skips this wait).
    public var extraMissionAvailableAt: Date? = nil
    /// Consecutive days the daily bonus has been claimed.
    public var streakCount: Int = 0
    /// Local dayKey of the most recent daily bonus claim, for consecutive-day streak continuity.
    public var lastBonusClaimedDayKey: Int = 0

    public init() {}

    public init(dayKey: Int,
                missions: [Mission],
                bonusReward: Double? = nil,
                isBonusClaimed: Bool = false,
                firstDayKey: Int = 0,
                extraMission: Mission? = nil,
                extraMissionAvailableAt: Date? = nil,
                streakCount: Int = 0,
                lastBonusClaimedDayKey: Int = 0) {
        self.dayKey = dayKey
        self.missions = missions
        self.bonusReward = bonusReward ?? Self.defaultBonus(for: missions)
        self.isBonusClaimed = isBonusClaimed
        self.firstDayKey = max(0, firstDayKey)
        self.extraMission = extraMission
        self.extraMissionAvailableAt = extraMissionAvailableAt
        self.streakCount = max(0, streakCount)
        self.lastBonusClaimedDayKey = max(0, lastBonusClaimedDayKey)
    }

    /// Every mission of a day shares one reward; the daily bonus scales with the 7-day streak.
    static func defaultBonus(for missions: [Mission], streakDay: Int = 1) -> Double {
        let base = (missions.map(\.reward).max() ?? 0) * MissionSystem.dailyBonusMultiplier
        return (base * MissionSystem.streakMultiplier(forDay: streakDay)).rounded()
    }

    /// All of today's missions are done (claimed or not). Never true for an empty day.
    public var isEverythingComplete: Bool { !missions.isEmpty && missions.allSatisfy(\.isComplete) }
    public var isBonusReady: Bool { isEverythingComplete && !isBonusClaimed }

    private enum CodingKeys: String, CodingKey {
        case dayKey, missions, bonusReward, isBonusClaimed
        case firstDayKey, extraMission, extraMissionAvailableAt, streakCount, lastBonusClaimedDayKey
    }

    /// Saves from before the bonus, extra mission or streak carry none of those keys: every new key defaults cleanly.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        dayKey                  = c.decodeOrDefault(.dayKey, 0)
        missions                = c.decodeLossyArray(Mission.self, forKey: .missions) ?? []
        bonusReward             = max(0, c.decodeOrDefault(.bonusReward, Self.defaultBonus(for: missions)))
        isBonusClaimed          = c.decodeOrDefault(.isBonusClaimed, false)
        firstDayKey             = max(0, c.decodeOrDefault(.firstDayKey, 0))
        extraMission            = c.decodeOrNil(Mission.self, forKey: .extraMission)
        extraMissionAvailableAt = c.decodeOrNil(Date.self, forKey: .extraMissionAvailableAt)
        streakCount             = max(0, c.decodeOrDefault(.streakCount, 0))
        lastBonusClaimedDayKey  = max(0, c.decodeOrDefault(.lastBonusClaimedDayKey, 0))
    }
}
