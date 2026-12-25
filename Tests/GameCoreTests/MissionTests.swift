import XCTest
@testable import GameCore

@MainActor
final class MissionTests: DotWorldTestCase {

    private func mission(_ kind: MissionKind) -> Mission? {
        store.missions.first { $0.kind == kind }
    }

    /// Replaces today's missions with a known set so progress tests do not depend on the date roll.
    private func forceMissions(_ kinds: [MissionKind], target: Int = 2, reward: Double = 150) {
        let key = MissionSystem.dayKey(for: clock.date, calendar: DotWorldTestSupport.calendar())
        let list = kinds.map { Mission(id: "\(key)-\($0.rawValue)", kind: $0, target: target, reward: reward) }
        store.testReplaceMissions(MissionState(dayKey: key, missions: list))
    }

    // MARK: Roll

    func test_threeMissions_distinctKinds_onInit() {
        XCTAssertEqual(store.missions.count, 3)
        XCTAssertEqual(Set(store.missions.map(\.kind)).count, 3)
        XCTAssertEqual(store.missionState.dayKey, 20261114)
    }

    func test_roll_isDeterministicPerDate() {
        let a = MissionSystem.roll(dayKey: 20261114, stallTier: 1, earningRate: 5, rating: 4)
        let b = MissionSystem.roll(dayKey: 20261114, stallTier: 1, earningRate: 5, rating: 4)
        XCTAssertEqual(a, b)
        let kinds = (20261101...20261130).map {
            MissionSystem.roll(dayKey: $0, stallTier: 0, earningRate: 0, rating: 4).map(\.kind)
        }
        XCTAssertGreaterThan(Set(kinds).count, 5, "different days draw different sets")
    }

    func test_roll_everyDayHasNoDuplicates() {
        for day in 1...28 {
            let kinds = MissionSystem.roll(dayKey: 20261100 + day, stallTier: 0, earningRate: 0, rating: 5).map(\.kind)
            XCTAssertEqual(Set(kinds).count, 3)
        }
    }

    func test_gourmetMission_usesTheRatingTheHUDShows() {
        XCTAssertNil(MissionSystem.blockedReason(kind: .serveGourmets, rating: 2.96), "2.96 reads 3.0")
        XCTAssertNotNil(MissionSystem.blockedReason(kind: .serveGourmets, rating: 2.94))
        let offered = (1...60).contains {
            MissionSystem.roll(dayKey: 20260100 + $0, stallTier: 0, earningRate: 0, rating: 2.96)
                .contains { $0.kind == .serveGourmets }
        }
        XCTAssertTrue(offered)
    }

    func test_gourmetMission_onlyWhenRatingAtLeastThree() {
        for day in 1...60 {
            let key = 20260100 + day
            let low = MissionSystem.roll(dayKey: key, stallTier: 0, earningRate: 0, rating: 2.94)
            XCTAssertFalse(low.contains { $0.kind == .serveGourmets })
            XCTAssertEqual(low.count, 3)
        }
        let offered = (1...60).contains {
            MissionSystem.roll(dayKey: 20260100 + $0, stallTier: 0, earningRate: 0, rating: 3.0)
                .contains { $0.kind == .serveGourmets }
        }
        XCTAssertTrue(offered)
    }

    func test_targets_scaleWithStallTier() {
        for (tier, expected) in [(0, 100), (1, 150), (2, 250)] {
            XCTAssertEqual(MissionSystem.target(for: .serveCustomers, stallTier: tier, earningRate: 0), expected)
        }
        XCTAssertEqual(MissionSystem.target(for: .harvest, stallTier: 0, earningRate: 0), 90)
        XCTAssertEqual(MissionSystem.target(for: .harvest, stallTier: 1, earningRate: 0), 140)
        XCTAssertEqual(MissionSystem.target(for: .cookDishes, stallTier: 0, earningRate: 0), 90)
        XCTAssertEqual(MissionSystem.target(for: .cookDishes, stallTier: 2, earningRate: 0), 220)
        XCTAssertEqual(MissionSystem.target(for: .triggerFever, stallTier: 2, earningRate: 0), 3)
        XCTAssertEqual(MissionSystem.target(for: .serveGourmets, stallTier: 0, earningRate: 0), 3)
        XCTAssertEqual(MissionSystem.target(for: .serveCustomers, stallTier: 9, earningRate: 0), 250)
    }

    func test_day1_defersTriggerFever_andDay2AllowsIt() {
        for day in 1...60 {
            let rolled = MissionSystem.roll(dayKey: 20260100 + day, stallTier: 0, earningRate: 0,
                                            rating: 2.5, allowFever: false)
            XCTAssertEqual(rolled.count, 3)
            XCTAssertFalse(rolled.contains { $0.kind == .triggerFever })
        }
        XCTAssertEqual(store.missionState.firstDayKey, store.missionState.dayKey)
        XCTAssertFalse(store.missions.contains { $0.kind == .triggerFever })

        let offeredDay2 = (1...60).contains { day in
            MissionSystem.roll(dayKey: 20260100 + day, stallTier: 0, earningRate: 0,
                               rating: 2.5, allowFever: true)
                .contains { $0.kind == .triggerFever }
        }
        XCTAssertTrue(offeredDay2)
    }

    func test_earnTarget_is240SecondsOfIncome_withBaseFloor_andCleanNumber() {
        XCTAssertEqual(MissionSystem.target(for: .earnCoins, stallTier: 0, earningRate: 0), 360)
        XCTAssertEqual(MissionSystem.target(for: .earnCoins, stallTier: 0, earningRate: 1.2), 360, "floor holds at early-game income")
        XCTAssertEqual(MissionSystem.target(for: .earnCoins, stallTier: 0, earningRate: 10.1), 2400)   // 2424 -> 2400
        XCTAssertEqual(MissionSystem.target(for: .earnCoins, stallTier: 0, earningRate: 40.27), 9700)  // 9664.8 -> 9700
    }

    func test_reward_isFiveMinutesOfIncome_min100_andFixedAtRoll() {
        XCTAssertEqual(MissionSystem.reward(earningRate: 0), 100)
        XCTAssertEqual(MissionSystem.reward(earningRate: 2), 600)
        XCTAssertEqual(MissionSystem.reward(earningRate: 0.2), 100)

        store.progress.earningRate = 10
        clock.date = DotWorldTestSupport.date(2026, 11, 15)
        store.tick(deltaTime: 1)
        XCTAssertTrue(store.missions.allSatisfy { $0.reward == 3000 })
        store.progress.earningRate = 1000
        XCTAssertTrue(store.missions.allSatisfy { $0.reward == 3000 }, "does not float with the rate")
    }

    func test_rewardAndEarnTarget_floorOnBestSalePrice() {
        // A mid/late save whose measured rate lags (just moved or prestiged) must not roll 100 coins.
        XCTAssertEqual(MissionSystem.reward(earningRate: 0, bestSalePrice: 540), 5400)
        XCTAssertEqual(MissionSystem.reward(earningRate: 100, bestSalePrice: 540), 30000, "rate still wins when higher")
        XCTAssertEqual(MissionSystem.reward(earningRate: 0, bestSalePrice: 3), 100, "minimum still applies")
        XCTAssertEqual(MissionSystem.target(for: .earnCoins, stallTier: 1, earningRate: 0, bestSalePrice: 540), 6500) // 6480
        XCTAssertEqual(MissionSystem.target(for: .earnCoins, stallTier: 1, earningRate: 100, bestSalePrice: 5), 24000)
        let rolled = MissionSystem.roll(dayKey: 20261114, stallTier: 2, earningRate: 0, rating: 4, bestSalePrice: 540)
        XCTAssertTrue(rolled.allSatisfy { $0.reward == 5400 })
    }

    func test_roll_usesBestUnlockedMenuPrice_atRollTime() {
        store.stall.menuTier = 2
        store.stall.locationTier = 1
        store.progress.earningRate = 0
        let price = EarningsSystem.salePrice(for: store.stall, menuIndex: 2, prestigeCount: store.progress.prestigeCount)
        clock.date = DotWorldTestSupport.date(2026, 11, 15)
        store.tick(deltaTime: 1)
        XCTAssertTrue(store.missions.allSatisfy { $0.reward == max(100, 10 * price) })
        XCTAssertGreaterThan(store.missions[0].reward, 100)
    }

    // MARK: Rollover

    func test_sameDay_keepsMissionsAndProgress() {
        forceMissions([.harvest, .cookDishes, .earnCoins])
        store.farm.plots[1].growth = 1
        store.stall.warehouse = 0
        store.harvest(plotIndex: 1)
        clock.date = DotWorldTestSupport.date(2026, 11, 14, 23, 59)
        store.tick(deltaTime: 1)
        XCTAssertEqual(mission(.harvest)?.progress, 1)
    }

    func test_rollover_atLocalMidnight() {
        let first = store.missions
        clock.date = DotWorldTestSupport.date(2026, 11, 14, 23, 59)
        store.tick(deltaTime: 1)
        XCTAssertEqual(store.missions, first)
        clock.date = DotWorldTestSupport.date(2026, 11, 15, 0, 0)
        store.tick(deltaTime: 1)
        XCTAssertEqual(store.missionState.dayKey, 20261115)
        XCTAssertTrue(store.missions.allSatisfy { $0.id.hasPrefix("20261115-") })
        XCTAssertTrue(store.missions.allSatisfy { $0.progress == 0 && !$0.isClaimed })
    }

    func test_rolloverCheck_isThrottledToOncePerSecond() {
        clock.date = DotWorldTestSupport.date(2026, 11, 15)
        store.tick(deltaTime: 0.5)
        XCTAssertEqual(store.missionState.dayKey, 20261114)
        store.tick(deltaTime: 0.5)
        XCTAssertEqual(store.missionState.dayKey, 20261115)
    }

    func test_rollover_onInit_whenSavedDayIsStale() {
        forceMissions([.harvest, .cookDishes, .earnCoins])
        store.collectCoins()   // save
        clock.date = DotWorldTestSupport.date(2026, 12, 1)
        let reloaded = makeStore()
        XCTAssertEqual(reloaded.missionState.dayKey, 20261201)
    }

    func test_sameDay_survivesRelaunch() {
        forceMissions([.harvest, .cookDishes, .earnCoins])
        store.farm.plots[1].growth = 1
        store.stall.warehouse = 0
        store.harvest(plotIndex: 1)
        let reloaded = makeStore()
        XCTAssertEqual(reloaded.missions.first { $0.kind == .harvest }?.progress, 1)
    }

    // MARK: Progress

    func test_serve_feedsServeAndGourmetMissions() {
        forceMissions([.serveCustomers, .serveGourmets, .earnCoins], target: 5)
        store.recordServed(waitTime: 1)
        store.recordServed(waitTime: 1, isGourmet: true)
        XCTAssertEqual(mission(.serveCustomers)?.progress, 2)
        XCTAssertEqual(mission(.serveGourmets)?.progress, 1)
    }

    func test_sell_feedsEarnCoins() {
        forceMissions([.earnCoins, .harvest, .cookDishes], target: 100)
        store.stall.menuStock[0] = 5
        _ = store.sellItem(menuIndex: 0)
        _ = store.sellItem(menuIndex: 0, isGourmet: true)
        XCTAssertEqual(mission(.earnCoins)?.progress, 100, "30 + 90 clamps at the target")
    }

    func test_manualAndWorkerHarvest_feedHarvest() {
        forceMissions([.harvest, .cookDishes, .earnCoins], target: 5)
        store.farm.plots[1].growth = 1
        store.stall.warehouse = 0
        store.harvest(plotIndex: 1)
        XCTAssertEqual(mission(.harvest)?.progress, 1)

        store.farm.plots[0].workerType = .alba
        store.farm.plots[0].isPlanted = true
        store.farm.plots[0].growth = 1
        store.tick(deltaTime: 0.1)
        XCTAssertEqual(mission(.harvest)?.progress, 2)
    }

    func test_goldenBonus_countsTowardEarnCoins() {
        forceMissions([.earnCoins, .harvest, .cookDishes], target: 1000)
        store.farm.plots[1].growth = 1
        store.farm.plots[1].isGolden = true
        store.stall.warehouse = 0
        store.harvest(plotIndex: 1)
        XCTAssertEqual(mission(.earnCoins)?.progress, 150)
    }

    func test_manualAndAutoCook_feedCook() {
        forceMissions([.cookDishes, .harvest, .earnCoins], target: 20)
        store.stall.warehouse = 5
        store.stall.menuStock[0] = 0
        store.startManualCook(menuIndex: 0)
        store.tick(deltaTime: 10)
        XCTAssertEqual(mission(.cookDishes)?.progress, 1)

        store.stall.menuCooks[0] = 1
        store.tick(deltaTime: 8)   // 0.14/s: at least one portion
        XCTAssertGreaterThanOrEqual(mission(.cookDishes)?.progress ?? 0, 2)
    }

    func test_fever_feedsFeverMission() {
        forceMissions([.triggerFever, .harvest, .cookDishes], target: 2)
        chargeFever()
        store.startFever()
        XCTAssertEqual(mission(.triggerFever)?.progress, 1)
    }

    func test_progress_clampsAtTarget() {
        forceMissions([.serveCustomers, .harvest, .cookDishes], target: 2)
        serve(5)
        XCTAssertEqual(mission(.serveCustomers)?.progress, 2)
    }

    // MARK: Claim

    func test_claim_paysOnce_andCountsInTotalEarned() {
        forceMissions([.serveCustomers, .harvest, .cookDishes], target: 2, reward: 250)
        let id = mission(.serveCustomers)!.id
        XCTAssertNil(store.claimMission(id: id), "incomplete")
        XCTAssertEqual(store.unclaimedCompletedMissionCount, 0)

        serve(2)
        XCTAssertEqual(store.unclaimedCompletedMissionCount, 1)
        let coins = store.stall.coins, earned = store.progress.totalEarned
        XCTAssertEqual(store.claimMission(id: id), 250)
        XCTAssertEqual(store.stall.coins, coins + 250)
        XCTAssertEqual(store.progress.totalEarned, earned + 250)
        XCTAssertNil(store.claimMission(id: id), "second claim pays nothing")
        XCTAssertEqual(store.stall.coins, coins + 250)
        XCTAssertEqual(store.unclaimedCompletedMissionCount, 0)
        XCTAssertNil(store.claimMission(id: "nope"))
    }

    func test_claim_persists() {
        forceMissions([.serveCustomers, .harvest, .cookDishes], target: 1)
        serve(1)
        let id = mission(.serveCustomers)!.id
        store.claimMission(id: id)
        XCTAssertEqual(makeStore().missions.first { $0.id == id }?.isClaimed, true)
    }

    func test_missionsSurviveNewRun() {
        forceMissions([.serveCustomers, .harvest, .cookDishes], target: 1, reward: 321)
        serve(1)
        let before = store.missions
        prepareForPrestige()
        XCTAssertTrue(store.startNewRun())
        XCTAssertEqual(store.missions, before)
        XCTAssertEqual(store.claimMission(id: before[0].id), 321)
    }

    // MARK: Extra mission

    func test_extraMission_unlocksViaAd_tracksProgress_andClearsNextDay() {
        forceMissions([.serveCustomers, .harvest, .cookDishes], target: 1, reward: 200)
        XCTAssertFalse(store.canShowExtraMissionOffer)
        XCTAssertNil(store.unlockExtraMission(viaAd: true))

        store.debugCompleteAllMissions()
        XCTAssertEqual(store.claimDailyBonus(), 400)
        XCTAssertTrue(store.canShowExtraMissionOffer)
        XCTAssertFalse(store.isExtraMissionFreeReady)
        XCTAssertEqual(store.extraMissionCooldownRemaining(), MissionSystem.extraMissionCooldown, accuracy: 1)
        XCTAssertNil(store.unlockExtraMission(viaAd: false), "cooldown still active")

        guard let extra = store.unlockExtraMission(viaAd: true) else {
            return XCTFail("expected extra mission")
        }
        XCTAssertFalse(Set(store.missions.map(\.kind)).contains(extra.kind), "distinct from today's 3")
        XCTAssertFalse(store.canShowExtraMissionOffer)
        XCTAssertNil(store.unlockExtraMission(viaAd: true), "only one extra mission per day")

        // Replace extra mission with a known kind to test progress + claim.
        var state = store.missionState
        state.extraMission = Mission(id: "20261114-extra-earnCoins", kind: .earnCoins, target: 30, reward: 250)
        store.testReplaceMissions(state)
        store.stall.menuStock[0] = 2
        _ = store.sellItem(menuIndex: 0)
        XCTAssertEqual(store.extraMission?.progress, 30)
        XCTAssertTrue(store.extraMission?.isComplete == true)
        XCTAssertEqual(store.claimMission(id: "20261114-extra-earnCoins"), 250)
        XCTAssertNil(store.claimMission(id: "20261114-extra-earnCoins"))

        clock.date = DotWorldTestSupport.date(2026, 11, 15)
        store.tick(deltaTime: 1)
        XCTAssertNil(store.extraMission)
    }

    func test_extraMission_unlocksFreeAfterCooldown() {
        forceMissions([.serveCustomers, .harvest, .cookDishes], target: 1, reward: 200)
        store.debugCompleteAllMissions()
        _ = store.claimDailyBonus()
        XCTAssertFalse(store.isExtraMissionFreeReady)

        clock.date = clock.date.addingTimeInterval(MissionSystem.extraMissionCooldown)
        XCTAssertTrue(store.isExtraMissionFreeReady)
        XCTAssertNotNil(store.unlockExtraMission(viaAd: false))
    }

    // MARK: 7-day streak

    func test_isConsecutiveDay_handlesMonthAndYearBoundaries() {
        let cal = DotWorldTestSupport.calendar()
        XCTAssertTrue(MissionSystem.isConsecutiveDay(previous: 20261114, current: 20261115, calendar: cal))
        XCTAssertTrue(MissionSystem.isConsecutiveDay(previous: 20260131, current: 20260201, calendar: cal))
        XCTAssertTrue(MissionSystem.isConsecutiveDay(previous: 20261231, current: 20270101, calendar: cal))
        XCTAssertFalse(MissionSystem.isConsecutiveDay(previous: 20261114, current: 20261116, calendar: cal))
        XCTAssertFalse(MissionSystem.isConsecutiveDay(previous: 20261114, current: 20261114, calendar: cal))
        XCTAssertFalse(MissionSystem.isConsecutiveDay(previous: 0, current: 20261114, calendar: cal))
    }

    func test_streak_scalesDailyBonusAcrossSevenDays_andResetsWhenMissed() {
        for dayOffset in 0..<8 {
            clock.date = DotWorldTestSupport.date(2026, 11, 14 + dayOffset)
            store.tick(deltaTime: 1)
            let expectedStreakDay = min(dayOffset + 1, 7)
            let expectedMult = MissionSystem.streakMultiplier(forDay: expectedStreakDay)
            XCTAssertEqual(store.currentMissionStreakDay, expectedStreakDay)
            XCTAssertEqual(store.dailyBonusStreakMultiplier, expectedMult)
            let singleReward = store.missions.map(\.reward).max() ?? 0
            XCTAssertEqual(store.dailyBonusReward, (singleReward * MissionSystem.dailyBonusMultiplier * expectedMult).rounded())

            store.debugCompleteAllMissions()
            XCTAssertNotNil(store.claimDailyBonus())
            XCTAssertEqual(store.missionStreakCount, dayOffset + 1)
        }
        // Day 8 stays capped at day 7's 2.5x multiplier.
        XCTAssertEqual(store.dailyBonusStreakMultiplier, 2.5)

        // Skip a day (jump from Nov 21 to Nov 23): streak resets to day 1.
        clock.date = DotWorldTestSupport.date(2026, 11, 23)
        store.tick(deltaTime: 1)
        XCTAssertEqual(store.missionStreakCount, 0)
        XCTAssertEqual(store.currentMissionStreakDay, 1)
        XCTAssertEqual(store.dailyBonusStreakMultiplier, 1.0)
    }

    func test_missionState_tolerantDecoding_defaultsNewFields_andDropsCorruptExtra() throws {
        let legacy = #"{"dayKey":20261114,"missions":[{"id":"a","kind":"harvest","target":15,"progress":2,"reward":120}],"bonusReward":240,"isBonusClaimed":true}"#
        let state = try JSONDecoder().decode(MissionState.self, from: Data(legacy.utf8))
        XCTAssertEqual(state.firstDayKey, 0)
        XCTAssertNil(state.extraMission)
        XCTAssertNil(state.extraMissionAvailableAt)
        XCTAssertEqual(state.streakCount, 0)
        XCTAssertEqual(state.lastBonusClaimedDayKey, 0)

        let corruptExtra = #"{"dayKey":20261114,"missions":[],"extraMission":{"id":"bad","kind":"nope","target":1}}"#
        let state2 = try JSONDecoder().decode(MissionState.self, from: Data(corruptExtra.utf8))
        XCTAssertNil(state2.extraMission)
    }
}

@MainActor
extension GameStore {
    func testReplaceMissions(_ state: MissionState) { replaceMissionsForTesting(state) }
}
