import Foundation

/// Positive gameplay moments eligible to prompt for an App Store rating.
public enum ReviewPromptPeak: Equatable {
    /// First relocation from 골목 (tier 0) to 시장 (tier 1).
    case firstRelocation(locationTier: Int)
    /// First 새봄 맞이 (prestige) finishes (`.newSpringDidFinish`).
    case firstNewSpring(prestigeCount: Int)
    /// Claiming the daily mission bonus on day >= 3.
    case dailyMissionBonus(dayIndex: Int)

    public var isEligiblePeak: Bool {
        switch self {
        case .firstRelocation(let tier):
            return tier == 1
        case .firstNewSpring(let prestigeCount):
            return prestigeCount == 1
        case .dailyMissionBonus(let dayIndex):
            return dayIndex >= ReviewPromptPolicy.minDailyBonusDay
        }
    }
}

/// Pure gating policy for App Store review prompts.
public enum ReviewPromptPolicy {
    public static let minSessions = 2
    public static let minPlaySeconds: TimeInterval = 30 * 60
    public static let minDailyBonusDay = 3

    public static func shouldPrompt(
        peak: ReviewPromptPeak,
        progress: PlayerProgress,
        appVersion: String,
        suppressSystemPrompts: Bool = false
    ) -> Bool {
        guard !suppressSystemPrompts else { return false }
        guard !appVersion.isEmpty else { return false }
        guard !progress.isFirstLaunch, progress.isShopNameSet else { return false }
        guard peak.isEligiblePeak else { return false }
        guard progress.lastReviewPromptVersion != appVersion else { return false }
        return progress.sessionCount >= minSessions || progress.totalPlaySeconds >= minPlaySeconds
    }
}
