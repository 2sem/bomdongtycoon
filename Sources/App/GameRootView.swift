import SwiftUI
import StoreKit
import GameCore
import GameUI

struct GameRootView: View {
    @EnvironmentObject var store: GameStore
    @EnvironmentObject var ads: RewardedAds
    @State private var showUpgrades = false
    @State private var showStaff = false
    @State private var showStats = false
    @State private var showPrestige = false
    @State private var showMissions = false
    @State private var staffTab: StaffTab = .assign
    @State private var coinTarget: CGPoint?
    @State private var locationToast: String?
    @State private var toastTask: Task<Void, Never>?
    @State private var showFeverPointer = false
    @State private var lastGoldenToast: Date?
    @State private var isAlertUp = false
    @State private var showBoostOffer = false
    @State private var showGiftOffer = false
    @State private var showFeverOffer = false
    @State private var showRenewalOffer = false
    @State private var showPartTimerOffer = false
    @State private var showMissionPointer = false
    @State private var missionToastGate = CooldownGate(interval: 30)
    @State private var flyerFullGate = CooldownGate(interval: 8)
    @AppStorage(FirstRunHint.flyerUseKey) private var flyerUses = 0
    @State private var didShowFlyerHint = false
    @State private var pendingReviewPeak: ReviewPromptPeak?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.requestReview) private var requestReview

    var body: some View {
        stageWithStateObservers
            .onReceive(NotificationCenter.default.publisher(for: .goldenPlotRipened)) { _ in
                showGoldenToast()
            }
            .onReceive(NotificationCenter.default.publisher(for: .requestHUDToast)) { note in
                guard !isIntroOverlayUp, let text = note.userInfo?["text"] as? String else { return }
                showToast(text, announcement: (note.userInfo?["announce"] as? String) ?? text)
            }
            .onReceive(NotificationCenter.default.publisher(for: .requestGiftOffer)) { _ in
                guard store.isGiftPresent, !isIntroOverlayUp else { return }
                store.isGiftHeld = true
                showGiftOffer = true
            }
            .modifier(AddFarmPlotConfirmation())
            .modifier(ExpandWarehouseConfirmation())
            .modifier(UnlockDishConfirmation())
            .onPreferenceChange(AlertUpKey.self) { isAlertUp = $0 }
            .overlay(alignment: .top) {
                if let toast = locationToast {
                    DotToast(text: toast)
                        .padding(.top, 96)
                        .padding(.horizontal, 16)
                        .transition(reduceMotion
                            ? .opacity
                            : .move(edge: .top).combined(with: .opacity))
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .locationTransitionDidFinish)) { note in
                guard let tier = note.userInfo?["tier"] as? Int else { return }
                showLocationToast(forTier: tier)
                triggerReview(for: .firstRelocation(locationTier: tier))
            }
            .onReceive(NotificationCenter.default.publisher(for: .newSpringDidFinish)) { _ in
                showNewSpringToast()
                triggerReview(for: .firstNewSpring(prestigeCount: store.progress.prestigeCount))
            }
            .onChange(of: store.isDailyBonusClaimed) { old, claimed in
                guard !old, claimed, !isIntroOverlayUp else { return }
                let day = DayCycle.dayIndex(playSeconds: store.progress.totalPlaySeconds)
                triggerReview(for: .dailyMissionBonus(dayIndex: day))
            }
            .onChange(of: canRequestReviewNow) { _, ready in
                if ready { flushPendingReviewIfReady() }
            }
    }

    @ViewBuilder
    private var stageWithStateObservers: some View {
        stageWithGameplayObservers
            .onChange(of: store.isFeverReady) { _, isReady in
                guard isReady, !isIntroOverlayUp, !FirstRunHint.fever.isDone else { return }
                FirstRunHint.fever.markDone()
                showFeverPointer = true
                showToast(String(format: String(localized: "dot.fever.firstReady"), Int(FeverSystem.duration)),
                          announcement: String(format: String(localized: "dot.fever.firstReady"), Int(FeverSystem.duration)))
            }
            // The pointer only makes sense while the button says FEVER!: the gauge decays if it is ignored.
            .onChange(of: store.isFeverReady) { _, isReady in
                if !isReady { showFeverPointer = false }
            }
            .onChange(of: store.isGiftPresent) { _, isPresent in
                if isPresent { ads.prepare(.gift) }
            }
            // A boost that runs out under the extend dialog leaves nothing to offer: without this the flag
            // stays set, the storefront stays held and the dialog reopens by itself after the cooldown.
            .onChange(of: store.isBoostAvailable || store.isBoostExtendable) { _, isOffered in
                if !isOffered { showBoostOffer = false }
            }
            .onChange(of: store.isFeverAdAvailable) { _, isAvailable in
                if !isAvailable { showFeverOffer = false }
            }
            .onChange(of: store.isRenewalAvailable) { _, isAvailable in
                if !isAvailable { showRenewalOffer = false }
            }
            .onChange(of: store.isPartTimerAvailable) { _, isAvailable in
                if !isAvailable { showPartTimerOffer = false }
            }
            .onChange(of: store.partTimerHires) { _, _ in announcePartTimer() }
            .onChange(of: store.rushStarts) { _, _ in announceRush() }
    }

    @ViewBuilder
    private var stageWithGameplayObservers: some View {
        stageWithSheets
            .onAppear(perform: handleAppear)
            .onChange(of: isIntroOverlayUp) { _, isUp in
                store.isSimulationPaused = isUp
            }
            .onChange(of: store.unclaimedCompletedMissionCount) { old, new in
                guard new > old, !isIntroOverlayUp else { return }
                announceMissionDone()
            }
            .onChange(of: store.payday) { _, payday in
                guard let payday, !isIntroOverlayUp else { return }
                announcePayday(payday)
            }
            .onChange(of: store.levelUps) { _, levelUps in
                guard let levelUps, !isIntroOverlayUp else { return }
                announceLevelUps(levelUps)
            }
            .onChange(of: store.isFlyerAvailable) { _, isAvailable in
                if isAvailable { announceFlyerOnce() }
            }
            .onChange(of: isIntroOverlayUp) { _, isUp in
                if !isUp, store.isFlyerAvailable { announceFlyerOnce() }
            }
            .onChange(of: store.flyerHandouts) { _, _ in announceFlyerUse() }
            .onChange(of: store.flyerDeclines) { _, _ in announceFlyerFull() }
    }

    @ViewBuilder
    private var stageWithSheets: some View {
        ZStack {
            GameSceneView(bottomReserve: 0, coinTarget: coinTarget, isStorefrontHeld: isStorefrontHeld)
            if store.progress.isFirstLaunch {
                TutorialOverlay()
            } else if !store.progress.isShopNameSet {
                ShopNameOverlay()
            }
            if store.offlineEarnings > 0 {
                OfflineEarningsPopup { completion in
                    ads.request(.offline, completion: completion)
                }
            }
            adOffers
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            HUDView(showUpgrades: $showUpgrades, showStaff: $showStaff, staffTab: $staffTab,
                    showPrestige: $showPrestige, showStats: $showStats,
                    showsRenewalChip: !isIntroOverlayUp,
                    onRenewalTap: { showRenewalOffer = true }) { coinTarget = $0 }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                HStack(spacing: 6) {
                    if !isIntroOverlayUp { FlyerButton(isPulsing: flyerUses == 0 && pulsingSurface == nil) }
                    Spacer(minLength: 4)
                    if !isIntroOverlayUp {
                        BoostChip(isPulsing: pulsingSurface == .boost, onTap: { showBoostOffer = true })
                            .fixedSize()
                    }
                    Spacer(minLength: 4)
                    FeverButton(isPulsing: !isIntroOverlayUp && pulsingSurface == .fever,
                                onTap: { showFeverOffer = true })
                        .overlay(alignment: .top) {
                            if showFeverPointer { HintArrowView().offset(y: -32) }
                        }
                }
                // Fixed height: the charging, ready and active forms differ by a point, and the scene
                // rebuilds the whole world (customers, tips, pops) whenever the bottom inset moves.
                .frame(height: FeverButton.slotHeight, alignment: .bottom)
                // Floats above the flyer button, outside the fixed slot, so it never moves the scene's inset.
                .overlay(alignment: .topLeading) {
                    if !isIntroOverlayUp {
                        PartTimerChip { showPartTimerOffer = true }
                            .offset(x: 8, y: -(FeverButton.slotHeight - 36))
                    }
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 8)
                DotTabBar(
                    onUpgrades: { showUpgrades = true },
                    onStaff: { staffTab = .assign; showStaff = true },
                    onMissions: { showMissionPointer = false; showMissions = true },
                    onStats: { showStats = true })
                    .overlay(alignment: .topLeading) {
                        if showMissionPointer {
                            // The mission tab is the third of four equal columns (0.5-0.75); the arrow leans right of its
                            // centre so it stays off the fever gauge.
                            GeometryReader { proxy in
                                HintArrowView(pixel: 3).position(x: proxy.size.width * 0.68, y: -12)
                            }
                        }
                    }
            }
        }
        .environment(\.dotPlaySound, { DotSound.shared.play($0.effect) })
        .sheet(isPresented: $showUpgrades) {
            UpgradeSheet(isPresented: $showUpgrades)
                .environmentObject(store)
        }
        .sheet(isPresented: $showPrestige) {
            PrestigeSheet(isPresented: $showPrestige) { showPrestige = false }
                .environmentObject(store)
        }
        .sheet(isPresented: $showStats) {
            StatsSheet(isPresented: $showStats)
                .environmentObject(store)
        }
        .sheet(isPresented: $showMissions) {
            MissionsSheet(isPresented: $showMissions)
                .environmentObject(store)
        }
        .sheet(isPresented: $showStaff) {
            StaffSheet(isPresented: $showStaff, tab: $staffTab)
                .environmentObject(store)
        }
    }

    /// `-dotSheet` (DEBUG): opens one screen straight away so it can be screenshot.
    private func openDebugSheet() {
        switch DotDebug.sheet {
        case "upgrades": showUpgrades = true
        case "staff": showStaff = true
        case "hire": staffTab = .hire; showStaff = true
        case "missions": showMissions = true
        case "stats": showStats = true
        case "prestige": showPrestige = true
        default: break
        }
    }

    private static let goldenToastCooldown: TimeInterval = 45

    private func showGoldenToast() {
        guard !isIntroOverlayUp else { return }
        if let last = lastGoldenToast, Date().timeIntervalSince(last) < Self.goldenToastCooldown { return }
        lastGoldenToast = Date()
        let text = String(localized: "dot.toast.golden")
        showToast(text, announcement: text)
    }

    private var isStorefrontHeld: Bool {
        showUpgrades || showStaff || showStats || showPrestige || showMissions || isAlertUp
            || showBoostOffer || showGiftOffer || showFeverOffer || showRenewalOffer || showPartTimerOffer
    }

    private var canRequestReviewNow: Bool {
        !isStorefrontHeld && !isIntroOverlayUp && store.offlineEarnings == 0
    }

    private func triggerReview(for peak: ReviewPromptPeak) {
        guard !DotDebug.suppressesSystemPrompts else { return }
        pendingReviewPeak = peak
        if canRequestReviewNow {
            flushPendingReviewIfReady()
        }
    }

    private func flushPendingReviewIfReady() {
        guard pendingReviewPeak != nil, canRequestReviewNow else { return }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(500))
            guard let peak = pendingReviewPeak, canRequestReviewNow else { return }
            pendingReviewPeak = nil
            let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
            guard store.consumeReviewPromptIfEligible(
                for: peak,
                appVersion: version,
                suppressSystemPrompts: DotDebug.suppressesSystemPrompts
            ) else { return }
            requestReview()
        }
    }

    // MARK: Rewarded offers

    /// The one rewarded prompt allowed to animate: the crate first (it animates in the scene), then the
    /// boost chip, then the fever recharge.
    private var pulsingSurface: AdPromptSurface? {
        guard !isIntroOverlayUp, !showBoostOffer, !showGiftOffer, !showFeverOffer, !showRenewalOffer,
              !showPartTimerOffer else { return nil }
        return AdPromptSurface.active(
            giftPresent: store.isGiftPresent,
            boostAvailable: store.isBoostAvailable && ads.isReady(.boost),
            feverAdAvailable: store.isFeverAdAvailable && ads.isReady(.fever))
    }

    @ViewBuilder
    private var adOffers: some View {
        if showBoostOffer, store.isBoostAvailable || store.isBoostExtendable {
            let extending = store.isBoostExtendable
            let minutes = Int(AdBoostSystem.boostDuration / 60)
            AdOfferDialog(
                title: String(localized: extending ? "dot.boost.extend.title" : "dot.boost.title"),
                message: String(format: String(localized: extending ? "dot.boost.extend.message" : "dot.boost.message"), minutes),
                actionTitle: String(localized: extending ? "dot.boost.extend.action" : "dot.boost.action"),
                isReady: ads.isReady(.boost),
                onWatch: {
                    ads.watch(.boost) {
                        if store.claimBoost() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
                        showBoostOffer = false
                    }
                },
                onClose: { showBoostOffer = false })
                .onAppear { ads.prepare(.boost) }
        }
        if showFeverOffer, store.isFeverAdAvailable {
            AdOfferDialog(
                title: String(localized: "dot.fever.offer.title"),
                message: String(localized: "dot.fever.offer.message"),
                actionTitle: String(localized: "dot.fever.offer.action"),
                isReady: ads.isReady(.fever),
                onWatch: {
                    ads.watch(.fever) {
                        if store.claimFeverAdCharge() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
                        showFeverOffer = false
                    }
                },
                onClose: { showFeverOffer = false })
                .onAppear { ads.prepare(.fever) }
        }
        if showRenewalOffer, store.isRenewalAvailable {
            RenewalDialog(
                isAdAvailable: ads.isAvailable,
                isAdReady: ads.isReady(.renewal),
                onPayCoins: { if store.renewShop(payment: .coins) { announceRenewal() } },
                onWatchAd: { ads.watch(.renewal) { if store.renewShop(payment: .ad) { announceRenewal() } } },
                onClose: { showRenewalOffer = false })
                .onAppear { ads.prepare(.renewal) }
        }
        if showPartTimerOffer, store.isPartTimerAvailable {
            PartTimerDialog(
                isAdAvailable: ads.isAvailable,
                isAdReady: ads.isReady(.partTimer),
                onPayCoins: { _ = store.hirePartTimer(payment: .coins) },
                onWatchAd: { ads.watch(.partTimer) { _ = store.hirePartTimer(payment: .ad) } },
                onClose: { showPartTimerOffer = false })
                .onAppear { ads.prepare(.partTimer) }
        }
        if showGiftOffer {
            AdOfferDialog(
                title: String(localized: "dot.gift.title"),
                message: String(format: String(localized: "dot.gift.message"), CoinFormat.string(store.giftAmount)),
                actionTitle: String(localized: "dot.gift.action"),
                isReady: ads.isReady(.gift),
                onWatch: {
                    ads.watch(.gift) {
                        if store.claimGift() != nil { UINotificationFeedbackGenerator().notificationOccurred(.success) }
                        closeGiftOffer()
                    }
                },
                onClose: closeGiftOffer)
                .onAppear { ads.prepare(.gift) }
        }
    }

    private func announceRenewal() {
        showRenewalOffer = false
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        DotSound.shared.play(.purchase)
        let text = String(format: String(localized: "dot.renewal.toast"),
                          String(format: "%.1f", RenewalSystem.resultingRating))
        showToast(text, announcement: text)
    }

    private func announcePartTimer() {
        showPartTimerOffer = false
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        DotSound.shared.play(.purchase)
        let text = String(localized: "dot.partTimer.toast")
        showToast(text, announcement: text)
    }

    private func announceRush() {
        let text = String(format: String(localized: "dot.rush.toast"), Int(RushSystem.duration / 60))
        showToast(text, announcement: text)
    }

    private func closeGiftOffer() {
        showGiftOffer = false
        store.isGiftHeld = false
    }

    /// When the button becomes available: once per session, until the player has used it three times.
    private func announceFlyerOnce() {
        guard !isIntroOverlayUp, !didShowFlyerHint, flyerUses < FirstRunHint.flyerHintLimit else { return }
        didShowFlyerHint = true
        let text = String(localized: "dot.flyer.hint")
        showToast(text, announcement: text)
    }

    private func announceFlyerUse() {
        flyerUses += 1
        guard flyerUses <= FirstRunHint.flyerHintLimit else { return }
        let text = String(localized: "dot.flyer.used")
        showToast(text, announcement: text)
    }

    private func announceFlyerFull() {
        guard flyerFullGate.fire(now: Date()) else { return }
        let text = String(localized: "dot.flyer.full")
        showToast(text, announcement: text)
    }

    // MARK: Mission announcement

    private static let missionPointerKey = "dot.hint.missionPointerCount"
    private static let missionPointerLimit = 3

    private func announceMissionDone() {
        if missionToastGate.fire(now: Date()) {
            let text = String(localized: "dot.mission.announce")
            showToast(text, announcement: text)
            DotSound.shared.play(.missionDone)
        }
        let shown = UserDefaults.standard.integer(forKey: Self.missionPointerKey)
        guard !showMissions, shown < Self.missionPointerLimit else { return }
        UserDefaults.standard.set(shown + 1, forKey: Self.missionPointerKey)
        showMissionPointer = true
    }

    private var isIntroOverlayUp: Bool {
        store.progress.isFirstLaunch || !store.progress.isShopNameSet
    }

    /// Shown once the scene has faded back in (see
    /// `.locationTransitionDidFinish`), held 2.5 s, then dismissed. The
    /// spec's VoiceOver line is announced with it.
    private func showLocationToast(forTier tier: Int) {
        guard UpgradeDefinitions.location.indices.contains(tier) else { return }
        let location = UpgradeDefinitions.location[tier]
        let multiplier = Int(location.saleMultiplier)
        showToast(
            String(format: String(localized: "dot.toast.moved"), location.destination, multiplier),
            announcement: String(format: String(localized: "dot.toast.moved.accessibility"),
                                 location.destination, multiplier))
    }

    /// The spring has been committed and the scene has faded back in: the success haptic, the toast
    /// and the VoiceOver line land together, on the new shop rather than under the black.
    private func showNewSpringToast() {
        let multiplier = PrestigeSystem.multiplierNumber(
            PrestigeSystem.legacyMultiplier(prestigeCount: store.progress.prestigeCount))
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        showToast(
            String(format: String(localized: "prestige.toast"), multiplier),
            announcement: String(format: String(localized: "prestige.toast.accessibility"), multiplier))
    }

    /// Payday: the amount now, and when some went unpaid the strike notice right after, since a
    /// toast holds one line and the second must not replace the first before it is read.
    private func announcePayday(_ payday: GameStore.Payday) {
        let paid = String(format: String(localized: "dot.payday.paid"), CoinFormat.string(payday.paid), payday.paidCount)
        showToast(paid, announcement: paid)
        DotSound.shared.play(payday.paid > 0 ? .coin : .error)
        guard payday.unpaidCount > 0 else { return }
        let unpaid: String
        if payday.shortfall > 0 {
            unpaid = String(format: String(localized: "dot.payday.unpaid.shortfall"),
                            CoinFormat.string(payday.shortfall), payday.unpaidCount)
        } else {
            unpaid = String(format: String(localized: "dot.payday.unpaid"), payday.unpaidCount)
        }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.7))
            showToast(unpaid, announcement: unpaid)
            DotSound.shared.play(.error)
        }
    }

    /// A worker levelled up by working: who, which level and the new wage, since the rise is automatic.
    /// Several in one tick share one toast, naming the first.
    private func announceLevelUps(_ levelUps: GameStore.LevelUps) {
        guard let first = levelUps.events.first else { return }
        var text = String(format: String(localized: "dot.levelup.toast"),
                          staffDisplayName(tier: first.tier), first.level,
                          CoinFormat.string(first.wageBefore), CoinFormat.string(first.wageAfter))
        if levelUps.events.count > 1 {
            text = String(format: String(localized: "dot.levelup.toast.more"), text, levelUps.events.count - 1)
        }
        showToast(text, announcement: text)
        DotSound.shared.play(.missionDone)
    }

    private func showToast(_ text: String, announcement: String) {
        AccessibilityNotification.Announcement(announcement).post()

        toastTask?.cancel()
        let animation: Animation = reduceMotion ? .easeInOut(duration: 0.2) : .spring(duration: 0.4)
        withAnimation(animation) { locationToast = text }
        toastTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.5))
            guard !Task.isCancelled else { return }
            withAnimation(animation) { locationToast = nil }
        }
    }
    private func handleAppear() {
        store.isSimulationPaused = isIntroOverlayUp
        openDebugSheet()
        // Held back so the toast lands after the splash instead of behind it.
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(3))
            if store.isFlyerAvailable { announceFlyerOnce() }
        }
    }
}

private extension DotSoundEffect {
    var effect: DotSound.Effect {
        switch self {
        case .tap: .tap
        case .purchase: .purchase
        case .error: .error
        case .missionDone: .missionDone
        case .feverStart: .feverStart
        }
    }
}

/// Set by the confirmation alerts so the storefront holds while one is open.
struct AlertUpKey: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}
