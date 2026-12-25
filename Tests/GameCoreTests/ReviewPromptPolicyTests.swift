import XCTest
@testable import GameCore

final class ReviewPromptPolicyTests: XCTestCase {

    private func eligibleProgress(
        sessions: Int = 2,
        playSeconds: TimeInterval = 300,
        lastVersion: String? = nil
    ) -> PlayerProgress {
        var p = PlayerProgress()
        p.isFirstLaunch = false
        p.isShopNameSet = true
        p.sessionCount = sessions
        p.totalPlaySeconds = playSeconds
        p.lastReviewPromptVersion = lastVersion
        return p
    }

    func test_peaks_onlyEligibleAtPositiveMoments() {
        let p = eligibleProgress()

        // First relocation (골목 -> 시장, tier 1) only.
        XCTAssertFalse(ReviewPromptPolicy.shouldPrompt(peak: .firstRelocation(locationTier: 0), progress: p, appVersion: "3.1.0"))
        XCTAssertTrue(ReviewPromptPolicy.shouldPrompt(peak: .firstRelocation(locationTier: 1), progress: p, appVersion: "3.1.0"))
        XCTAssertFalse(ReviewPromptPolicy.shouldPrompt(peak: .firstRelocation(locationTier: 2), progress: p, appVersion: "3.1.0"))

        // First 새봄 맞이 (prestigeCount == 1) only.
        XCTAssertFalse(ReviewPromptPolicy.shouldPrompt(peak: .firstNewSpring(prestigeCount: 0), progress: p, appVersion: "3.1.0"))
        XCTAssertTrue(ReviewPromptPolicy.shouldPrompt(peak: .firstNewSpring(prestigeCount: 1), progress: p, appVersion: "3.1.0"))
        XCTAssertFalse(ReviewPromptPolicy.shouldPrompt(peak: .firstNewSpring(prestigeCount: 2), progress: p, appVersion: "3.1.0"))

        // Daily mission bonus on day >= 3.
        XCTAssertFalse(ReviewPromptPolicy.shouldPrompt(peak: .dailyMissionBonus(dayIndex: 0), progress: p, appVersion: "3.1.0"))
        XCTAssertFalse(ReviewPromptPolicy.shouldPrompt(peak: .dailyMissionBonus(dayIndex: 2), progress: p, appVersion: "3.1.0"))
        XCTAssertTrue(ReviewPromptPolicy.shouldPrompt(peak: .dailyMissionBonus(dayIndex: 3), progress: p, appVersion: "3.1.0"))
        XCTAssertTrue(ReviewPromptPolicy.shouldPrompt(peak: .dailyMissionBonus(dayIndex: 7), progress: p, appVersion: "3.1.0"))
    }

    func test_engagementGate_requiresTwoSessionsOrThirtyMinutes() {
        let peak = ReviewPromptPeak.firstRelocation(locationTier: 1)

        XCTAssertFalse(ReviewPromptPolicy.shouldPrompt(
            peak: peak,
            progress: eligibleProgress(sessions: 1, playSeconds: 1799),
            appVersion: "3.1.0"
        ))
        XCTAssertTrue(ReviewPromptPolicy.shouldPrompt(
            peak: peak,
            progress: eligibleProgress(sessions: 2, playSeconds: 60),
            appVersion: "3.1.0"
        ))
        XCTAssertTrue(ReviewPromptPolicy.shouldPrompt(
            peak: peak,
            progress: eligibleProgress(sessions: 1, playSeconds: 1800),
            appVersion: "3.1.0"
        ))
    }

    func test_versionGate_promptsAtMostOncePerAppVersion() {
        let peak = ReviewPromptPeak.firstRelocation(locationTier: 1)

        XCTAssertFalse(ReviewPromptPolicy.shouldPrompt(
            peak: peak,
            progress: eligibleProgress(lastVersion: "3.1.0"),
            appVersion: "3.1.0"
        ))
        XCTAssertTrue(ReviewPromptPolicy.shouldPrompt(
            peak: peak,
            progress: eligibleProgress(lastVersion: "3.1.0"),
            appVersion: "3.2.0"
        ))
        XCTAssertFalse(ReviewPromptPolicy.shouldPrompt(
            peak: peak,
            progress: eligibleProgress(lastVersion: nil),
            appVersion: ""
        ))
    }

    func test_suppressSystemPrompts_andOnboardingBlockPrompt() {
        let peak = ReviewPromptPeak.firstNewSpring(prestigeCount: 1)

        XCTAssertFalse(ReviewPromptPolicy.shouldPrompt(
            peak: peak,
            progress: eligibleProgress(),
            appVersion: "3.1.0",
            suppressSystemPrompts: true
        ))

        var firstLaunch = eligibleProgress()
        firstLaunch.isFirstLaunch = true
        XCTAssertFalse(ReviewPromptPolicy.shouldPrompt(peak: peak, progress: firstLaunch, appVersion: "3.1.0"))

        var unnamed = eligibleProgress()
        unnamed.isShopNameSet = false
        XCTAssertFalse(ReviewPromptPolicy.shouldPrompt(peak: peak, progress: unnamed, appVersion: "3.1.0"))
    }

    @MainActor
    func test_gameStore_recordsSessions_consumesOncePerVersion_andSurvivesPrestige() {
        let suite = "ReviewPromptPolicyTests.\(UUID().uuidString)"
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let defaults = UserDefaults(suiteName: suite)!

        let store = GameStore(defaults: defaults)
        store.markFirstLaunchComplete()
        store.setShopName("봄동")

        // First session only, <30 min: blocked.
        store.recordSessionStart()
        XCTAssertEqual(store.progress.sessionCount, 1)
        XCTAssertFalse(store.consumeReviewPromptIfEligible(
            for: .firstRelocation(locationTier: 1),
            appVersion: "3.1.0"
        ))
        XCTAssertNil(store.progress.lastReviewPromptVersion)

        // Second session: suppressed QA run does not consume.
        store.recordSessionStart()
        XCTAssertEqual(store.progress.sessionCount, 2)
        XCTAssertFalse(store.consumeReviewPromptIfEligible(
            for: .firstRelocation(locationTier: 1),
            appVersion: "3.1.0",
            suppressSystemPrompts: true
        ))
        XCTAssertNil(store.progress.lastReviewPromptVersion)

        // Normal run consumes and persists version.
        XCTAssertTrue(store.consumeReviewPromptIfEligible(
            for: .firstRelocation(locationTier: 1),
            appVersion: "3.1.0"
        ))
        XCTAssertEqual(store.progress.lastReviewPromptVersion, "3.1.0")

        // Same version cannot prompt again, even on another peak.
        XCTAssertFalse(store.consumeReviewPromptIfEligible(
            for: .dailyMissionBonus(dayIndex: 5),
            appVersion: "3.1.0"
        ))

        // Survives prestige (new spring).
        store.stall.stallTier = UpgradeDefinitions.stall.count - 1
        store.stall.locationTier = UpgradeDefinitions.location.count - 1
        XCTAssertTrue(store.startNewRun())
        XCTAssertEqual(store.progress.sessionCount, 2)
        XCTAssertEqual(store.progress.lastReviewPromptVersion, "3.1.0")

        // Next app version can prompt on a new peak.
        XCTAssertTrue(store.consumeReviewPromptIfEligible(
            for: .firstNewSpring(prestigeCount: store.progress.prestigeCount),
            appVersion: "3.2.0"
        ))
        XCTAssertEqual(store.progress.lastReviewPromptVersion, "3.2.0")
    }
}
