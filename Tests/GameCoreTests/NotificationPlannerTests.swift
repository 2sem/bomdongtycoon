import XCTest
@testable import GameCore

final class NotificationPlannerTests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Seoul")!
        return cal
    }

    private func makeDate(year: Int, month: Int, day: Int, hour: Int, minute: Int = 0) -> Date {
        let comps = DateComponents(year: year, month: month, day: day, hour: hour, minute: minute, second: 0)
        return calendar.date(from: comps)!
    }

    private func playableProgress(earningRate: Double = 25, lastActiveDate: Date? = nil) -> PlayerProgress {
        var p = PlayerProgress()
        p.isFirstLaunch = false
        p.isShopNameSet = true
        p.earningRate = earningRate
        p.lastActiveDate = lastActiveDate
        return p
    }

    private func missions(progress: Int = 0, claimed: Bool = false, bonusClaimed: Bool = false) -> MissionState {
        let m = Mission(
            id: "20261225-harvest",
            kind: .harvest,
            target: 15,
            progress: progress,
            isClaimed: claimed,
            reward: 100
        )
        return MissionState(dayKey: 20261225, missions: [m], isBonusClaimed: bonusClaimed)
    }

    func test_skipsAllDuringOnboarding() {
        let now = makeDate(year: 2026, month: 12, day: 25, hour: 14)

        var firstLaunch = playableProgress()
        firstLaunch.isFirstLaunch = true
        XCTAssertTrue(NotificationPlanner.plan(
            progress: firstLaunch,
            missionState: missions(progress: 3),
            now: now,
            calendar: calendar
        ).isEmpty)

        var unnamed = playableProgress()
        unnamed.isShopNameSet = false
        XCTAssertTrue(NotificationPlanner.plan(
            progress: unnamed,
            missionState: missions(progress: 3),
            now: now,
            calendar: calendar
        ).isEmpty)
    }

    func test_activeIncomeOnly_schedulesOfflineCapAtMaxOfflineHours() {
        let now = makeDate(year: 2026, month: 12, day: 25, hour: 14)
        let plans = NotificationPlanner.plan(
            progress: playableProgress(earningRate: 12),
            missionState: missions(progress: 0),
            now: now,
            calendar: calendar
        )

        XCTAssertEqual(plans.count, 1)
        let plan = plans[0]
        XCTAssertEqual(plan.kind, .offlineCap)
        XCTAssertEqual(plan.titleKey, "dot.notif.offlineCap.title")
        XCTAssertEqual(plan.bodyKey, "dot.notif.offlineCap.body")
        XCTAssertEqual(plan.trigger, .timeInterval(GameStore.maxOfflineHours * 3600))
        XCTAssertEqual(plan.fireDate, now.addingTimeInterval(GameStore.maxOfflineHours * 3600))
    }

    func test_zeroIncome_skipsOfflineCap() {
        let now = makeDate(year: 2026, month: 12, day: 25, hour: 14)
        let plans = NotificationPlanner.plan(
            progress: playableProgress(earningRate: 0),
            missionState: missions(progress: 0),
            now: now,
            calendar: calendar
        )
        XCTAssertTrue(plans.isEmpty)
    }

    func test_touchedMissions_schedulesNextLocalMorningAfterDayRollover() {
        // 02:00 on Dec 25: the mission day key does not roll over until Dec 26 00:00,
        // so the next morning after rollover is Dec 26 09:00 (not Dec 25 09:00).
        let earlyMorning = makeDate(year: 2026, month: 12, day: 25, hour: 2, minute: 15)
        let expectedFire = makeDate(year: 2026, month: 12, day: 26, hour: 9, minute: 0)

        let plans = NotificationPlanner.plan(
            progress: playableProgress(earningRate: 0),
            missionState: missions(progress: 1),
            now: earlyMorning,
            calendar: calendar
        )

        XCTAssertEqual(plans.count, 1)
        let plan = plans[0]
        XCTAssertEqual(plan.kind, .newMissions)
        XCTAssertEqual(plan.titleKey, "dot.notif.newMissions.title")
        XCTAssertEqual(plan.bodyKey, "dot.notif.newMissions.body")
        XCTAssertEqual(plan.fireDate, expectedFire)
        if case .dateComponents(let comps) = plan.trigger {
            XCTAssertEqual(comps.year, 2026)
            XCTAssertEqual(comps.month, 12)
            XCTAssertEqual(comps.day, 26)
            XCTAssertEqual(comps.hour, 9)
            XCTAssertEqual(comps.minute, 0)
        } else {
            XCTFail("Expected dateComponents trigger for newMissions")
        }
    }

    func test_claimedOrBonusClaimedMissions_countAsTouched() {
        let now = makeDate(year: 2026, month: 12, day: 25, hour: 23, minute: 30)
        let expectedFire = makeDate(year: 2026, month: 12, day: 26, hour: 9, minute: 0)

        let claimedPlans = NotificationPlanner.plan(
            progress: playableProgress(earningRate: 0),
            missionState: missions(progress: 0, claimed: true),
            now: now,
            calendar: calendar
        )
        XCTAssertEqual(claimedPlans.map(\.kind), [.newMissions])
        XCTAssertEqual(claimedPlans.first?.fireDate, expectedFire)

        let bonusPlans = NotificationPlanner.plan(
            progress: playableProgress(earningRate: 0),
            missionState: missions(progress: 0, bonusClaimed: true),
            now: now,
            calendar: calendar
        )
        XCTAssertEqual(bonusPlans.map(\.kind), [.newMissions])
    }

    func test_bothConditionsMet_schedulesTwoCappedRequests() {
        let now = makeDate(year: 2026, month: 12, day: 25, hour: 20)
        let plans = NotificationPlanner.plan(
            progress: playableProgress(earningRate: 40),
            missionState: missions(progress: 5),
            now: now,
            calendar: calendar
        )

        XCTAssertEqual(plans.count, 2)
        XCTAssertLessThanOrEqual(plans.count, NotificationPlanner.maxPendingRequests)
        XCTAssertEqual(plans.map(\.kind), [.offlineCap, .newMissions])
    }

    func test_pendingOfflineEarnings_accountsForElapsedTimeTowardCap() {
        let now = makeDate(year: 2026, month: 12, day: 25, hour: 20)

        let fiveHoursAgo = now.addingTimeInterval(-5 * 3600)
        let partial = NotificationPlanner.plan(
            progress: playableProgress(earningRate: 40, lastActiveDate: fiveHoursAgo),
            missionState: missions(progress: 0),
            offlineEarningsPending: true,
            now: now,
            calendar: calendar
        )
        XCTAssertEqual(partial.count, 1)
        XCTAssertEqual(partial[0].trigger, .timeInterval(3 * 3600))

        let nineHoursAgo = now.addingTimeInterval(-9 * 3600)
        let alreadyCapped = NotificationPlanner.plan(
            progress: playableProgress(earningRate: 40, lastActiveDate: nineHoursAgo),
            missionState: missions(progress: 0),
            offlineEarningsPending: true,
            now: now,
            calendar: calendar
        )
        XCTAssertTrue(alreadyCapped.isEmpty)
    }

    @MainActor
    func test_gameStorePlannedNotifications_usesStoreState() {
        let suite = "NotificationPlannerTests.\(UUID().uuidString)"
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }

        let now = makeDate(year: 2026, month: 12, day: 25, hour: 18)
        let store = GameStore(
            defaults: UserDefaults(suiteName: suite)!,
            now: { now },
            calendar: calendar
        )
        store.markFirstLaunchComplete()
        store.setShopName("봄동")
        store.progress.earningRate = 30
        store.replaceMissionsForTesting(missions(progress: 2))

        let plans = store.plannedNotifications()
        XCTAssertEqual(plans.map(\.kind), [.offlineCap, .newMissions])
    }
}
