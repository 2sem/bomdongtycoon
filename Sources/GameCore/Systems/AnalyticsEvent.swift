import Foundation

/// Fixed, non-PII gameplay funnel events for balance tuning.
/// `GameCore` emits these through `GameStore.onAnalyticsEvent`; the app target forwards them to
/// Firebase Analytics when not running under QA/autoplay flags.
public enum AnalyticsEvent: Equatable, Sendable {
    public enum UpgradeCategory: String, Equatable, Sendable {
        case stall, menu, location, staff, recipe, renovation, warehouse, farm
    }

    case tutorialComplete(seconds: Int)
    case purchaseUpgrade(type: UpgradeCategory, tier: Int, playSeconds: Int)
    case relocate(tier: Int, playSeconds: Int)
    case newSpring(prestigeCount: Int, playSeconds: Int)
    case paydayStrike(unpaidCount: Int)
    case adReward(placement: AdPlacement)
    case missionClaim(kind: MissionKind)
    case dailyBonus(kind: String)

    public var name: String {
        switch self {
        case .tutorialComplete: "tutorial_complete"
        case .purchaseUpgrade:  "purchase_upgrade"
        case .relocate:         "relocate"
        case .newSpring:        "new_spring"
        case .paydayStrike:     "payday_strike"
        case .adReward:         "ad_reward"
        case .missionClaim:     "mission_claim"
        case .dailyBonus:       "daily_bonus"
        }
    }

    public var parameters: [String: Any] {
        switch self {
        case .tutorialComplete(let seconds):
            return ["seconds": max(0, seconds)]
        case .purchaseUpgrade(let type, let tier, let playSeconds):
            return [
                "type": type.rawValue,
                "tier": tier,
                "play_seconds": max(0, playSeconds)
            ]
        case .relocate(let tier, let playSeconds):
            return [
                "tier": tier,
                "play_seconds": max(0, playSeconds)
            ]
        case .newSpring(let prestigeCount, let playSeconds):
            return [
                "prestige_count": prestigeCount,
                "play_seconds": max(0, playSeconds)
            ]
        case .paydayStrike(let unpaidCount):
            return ["unpaid_count": unpaidCount]
        case .adReward(let placement):
            return ["placement": placement.rawValue]
        case .missionClaim(let kind):
            return ["kind": kind.rawValue]
        case .dailyBonus(let kind):
            return ["kind": kind]
        }
    }
}
