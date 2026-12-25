import XCTest
@testable import GameCore

@MainActor
final class AnalyticsEventTests: XCTestCase {

    private var suiteName: String!
    private var store: GameStore!
    private var recorded: [AnalyticsEvent] = []

    override func setUp() async throws {
        try await super.setUp()
        suiteName = "AnalyticsEventTests.\(UUID().uuidString)"
        recorded = []
        store = GameStore(defaults: UserDefaults(suiteName: suiteName)!)
        store.onAnalyticsEvent = { [weak self] event in
            self?.recorded.append(event)
        }
    }

    override func tearDown() async throws {
        UserDefaults.standard.removePersistentDomain(forName: suiteName)
        store = nil
        recorded = []
        try await super.tearDown()
    }

    func test_tutorialComplete_emitsOnceWithSeconds() {
        store.markFirstLaunchComplete(durationSeconds: 18)
        store.markFirstLaunchComplete(durationSeconds: 42)

        XCTAssertEqual(recorded, [.tutorialComplete(seconds: 18)])
        XCTAssertEqual(recorded[0].name, "tutorial_complete")
        XCTAssertEqual(recorded[0].parameters["seconds"] as? Int, 18)
    }

    func test_purchaseUpgrades_andRelocate_emitExpectedEvents() {
        store.progress.totalPlaySeconds = 320
        store.stall.coins = 1_000_000

        store.purchaseUpgrade(.stall)
        store.purchaseUpgrade(.stall)
        store.purchaseUpgrade(.menu)
        store.purchaseUpgrade(.location)
        store.purchaseUpgrade(.warehouse)
        store.purchaseUpgrade(.farm)
        store.purchaseUpgrade(.recipe(menuIndex: 0))
        store.purchaseUpgrade(.renovation)
        _ = store.hireWorker(tier: 1)
        _ = store.hireFarmer()
        _ = store.hireVeteranAlba()

        XCTAssertEqual(recorded, [
            .purchaseUpgrade(type: .stall, tier: 1, playSeconds: 320),
            .purchaseUpgrade(type: .stall, tier: 2, playSeconds: 320),
            .purchaseUpgrade(type: .menu, tier: 1, playSeconds: 320),
            .purchaseUpgrade(type: .location, tier: 1, playSeconds: 320),
            .relocate(tier: 1, playSeconds: 320),
            .purchaseUpgrade(type: .warehouse, tier: 1, playSeconds: 320),
            .purchaseUpgrade(type: .farm, tier: store.farm.plots.count, playSeconds: 320),
            .purchaseUpgrade(type: .recipe, tier: 1, playSeconds: 320),
            .purchaseUpgrade(type: .renovation, tier: 1, playSeconds: 320),
            .purchaseUpgrade(type: .staff, tier: 1, playSeconds: 320),
            .purchaseUpgrade(type: .staff, tier: 4, playSeconds: 320),
            .purchaseUpgrade(type: .staff, tier: 5, playSeconds: 320),
        ])

        XCTAssertEqual(recorded[0].name, "purchase_upgrade")
        XCTAssertEqual(recorded[0].parameters["type"] as? String, "stall")
        XCTAssertEqual(recorded[0].parameters["tier"] as? Int, 1)
        XCTAssertEqual(recorded[0].parameters["play_seconds"] as? Int, 320)

        XCTAssertEqual(recorded[4].name, "relocate")
        XCTAssertEqual(recorded[4].parameters["tier"] as? Int, 1)
        XCTAssertEqual(recorded[4].parameters["play_seconds"] as? Int, 320)
    }

    func test_newSpring_emitsPrestigeCountAndPlaySeconds() {
        store.progress.totalPlaySeconds = 4_500
        store.stall.stallTier = UpgradeDefinitions.stall.count - 1
        store.stall.locationTier = UpgradeDefinitions.location.count - 1

        XCTAssertTrue(store.startNewRun())
        XCTAssertEqual(recorded, [.newSpring(prestigeCount: 1, playSeconds: 4_500)])
        XCTAssertEqual(recorded[0].name, "new_spring")
        XCTAssertEqual(recorded[0].parameters["prestige_count"] as? Int, 1)
        XCTAssertEqual(recorded[0].parameters["play_seconds"] as? Int, 4_500)
    }

    func test_paydayStrike_emitsOnlyWhenWorkersGoUnpaid() throws {
        store.stall.coins = 500
        _ = store.hireWorker(tier: 1)
        recorded.removeAll()

        // Drain coins so the hired worker cannot be paid when the day rolls over.
        store.stall.coins = 0
        store.progress.totalPlaySeconds = DayCycle.loopSeconds - 1
        store.progress.lastWageDay = 0

        store.tick(deltaTime: 2)

        let unpaid = try XCTUnwrap(store.payday?.unpaidCount)
        XCTAssertGreaterThan(unpaid, 0)
        XCTAssertEqual(recorded, [.paydayStrike(unpaidCount: unpaid)])
        XCTAssertEqual(recorded[0].name, "payday_strike")
        XCTAssertEqual(recorded[0].parameters["unpaid_count"] as? Int, unpaid)
    }

    func test_paydayFullyPaid_doesNotEmitStrike() {
        store.stall.coins = 50_000
        _ = store.hireWorker(tier: 1)
        recorded.removeAll()

        store.progress.totalPlaySeconds = DayCycle.loopSeconds - 1
        store.progress.lastWageDay = 0
        store.tick(deltaTime: 2)

        XCTAssertEqual(store.payday?.unpaidCount, 0)
        XCTAssertTrue(recorded.isEmpty)
    }

    func test_missionClaim_andDailyBonus_emitExpectedKinds() {
        let m1 = Mission(id: "20261224-harvest", kind: .harvest, target: 5, progress: 5, isClaimed: false, reward: 100)
        let m2 = Mission(id: "20261224-serve", kind: .serveCustomers, target: 3, progress: 3, isClaimed: false, reward: 100)
        store.replaceMissionsForTesting(MissionState(dayKey: 20261224, missions: [m1, m2]))

        XCTAssertNotNil(store.claimMission(id: m1.id))
        XCTAssertNotNil(store.claimDailyBonus(multiplier: 2))

        XCTAssertEqual(recorded, [
            .missionClaim(kind: .harvest),
            .dailyBonus(kind: "ad_x2"),
        ])
        XCTAssertEqual(recorded[0].name, "mission_claim")
        XCTAssertEqual(recorded[0].parameters["kind"] as? String, "harvest")
        XCTAssertEqual(recorded[1].name, "daily_bonus")
        XCTAssertEqual(recorded[1].parameters["kind"] as? String, "ad_x2")
    }

    func test_adReward_payloadMatchesContract() {
        for placement in AdPlacement.allCases {
            let event = AnalyticsEvent.adReward(placement: placement)
            XCTAssertEqual(event.name, "ad_reward")
            XCTAssertEqual(event.parameters["placement"] as? String, placement.rawValue)
        }
    }
}
