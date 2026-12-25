import SwiftUI
import UIKit
import GameCore

/// Today's three missions, with claim buttons and a countdown to the next set.
public struct MissionsSheet: View {
    @EnvironmentObject var store: GameStore
    @EnvironmentObject var ads: RewardedAds
    @Environment(\.dotPlaySound) private var play
    @Binding public var isPresented: Bool

    public init(isPresented: Binding<Bool>) {
        self._isPresented = isPresented
    }

    public var body: some View {
        DotSheet(title: String(localized: "dot.mission.title"), onClose: { isPresented = false }) {
            DotScroll {
                ForEach(store.missions) { mission in
                    MissionRow(mission: mission,
                               blockedReason: MissionSystem.blockedReason(kind: mission.kind, rating: store.progress.rating),
                               isAdReady: ads.isReady(.mission),
                               onClaim: { claim(mission, multiplier: 1) },
                               onClaimDoubled: { claimWithAd(mission) })
                }
                if !store.missions.isEmpty {
                    BonusRow(reward: store.dailyBonusReward, isReady: store.isDailyBonusReady,
                             isClaimed: store.isDailyBonusClaimed,
                             done: store.missions.filter(\.isComplete).count, total: store.missions.count,
                             streakMultiplier: store.dailyBonusStreakMultiplier,
                             isAdReady: ads.isReady(.mission),
                             onClaim: { claimBonus(multiplier: 1) },
                             onClaimDoubled: { ads.watch(.mission) { claimBonus(multiplier: 2) } })
                }
                if let extra = store.extraMission {
                    MissionRow(mission: extra,
                               blockedReason: MissionSystem.blockedReason(kind: extra.kind, rating: store.progress.rating),
                               badge: String(localized: "dot.mission.extra.badge"),
                               isAdReady: ads.isReady(.mission),
                               onClaim: { claim(extra, multiplier: 1) },
                               onClaimDoubled: { claimWithAd(extra) })
                } else if store.canShowExtraMissionOffer {
                    ExtraMissionOfferRow(
                        cooldownRemaining: { store.extraMissionCooldownRemaining(at: $0) },
                        isAdReady: ads.isReady(.mission),
                        onUnlockFree: { unlockExtra(viaAd: false) },
                        onUnlockAd: { ads.watch(.mission) { unlockExtra(viaAd: true) } })
                }
                if !store.missions.isEmpty {
                    StreakCard(streakCount: store.missionStreakCount,
                               currentStreakDay: store.currentMissionStreakDay,
                               isBonusClaimed: store.isDailyBonusClaimed)
                }
                MissionCountdown()
                    .frame(maxWidth: .infinity)
                    .padding(.top, 4)
            }
        }
        .onAppear { ads.prepare(.mission) }
    }

    private func claim(_ mission: Mission, multiplier: Double) {
        guard store.claimMission(id: mission.id, multiplier: multiplier) != nil else { return }
        play(.missionDone)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    private func claimWithAd(_ mission: Mission) {
        ads.watch(.mission) { claim(mission, multiplier: 2) }
    }

    private func claimBonus(multiplier: Double) {
        guard store.claimDailyBonus(multiplier: multiplier) != nil else { return }
        play(.missionDone)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    private func unlockExtra(viaAd: Bool) {
        guard store.unlockExtraMission(viaAd: viaAd) != nil else { return }
        play(.tap)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}

// MARK: - Row

private struct MissionRow: View {
    let mission: Mission
    var blockedReason: MissionBlock?
    var badge: String? = nil
    let isAdReady: Bool
    let onClaim: () -> Void
    let onClaimDoubled: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isReady: Bool { mission.isComplete && !mission.isClaimed }

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            DotImage(Self.icon(mission.kind), scale: 2)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 4) {
                    if let badge {
                        Text(badge)
                            .dotText(.caption, color: DotPalette.ink)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(DotPalette.leafLight)
                            .overlay { Rectangle().strokeBorder(DotPalette.ink, lineWidth: 1) }
                    }
                    Text(Self.title(mission)).dotText(.bold).fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 6) {
                    DotProgressBar(value: Double(mission.progress) / Double(max(mission.target, 1)),
                                   tint: isReady || mission.isClaimed ? .gold : .leaf)
                    Text("\(CoinFormat.string(Double(mission.progress)))/\(CoinFormat.string(Double(mission.target)))")
                        .dotText(.caption, color: DotPalette.textSecondary)
                        .fixedSize()
                }
                HStack(spacing: 4) {
                    DotImage("dot_ui_coin", scale: 1)
                    Text(CoinFormat.string(mission.reward)).dotText(.bold, color: DotPalette.goldDark)
                }
                if let reason = blockedReason, !mission.isComplete {
                    DotHint(icon: "dot_ui_lock", text: Self.text(for: reason), color: DotPalette.orangeDark)
                }
            }
            trailing
        }
        .dotPanel(.light, padding: EdgeInsets(top: 10, leading: 10, bottom: 10, trailing: 10))
        .overlay(alignment: .topTrailing) {
            if isReady { readyFlag }
        }
        .opacity(mission.isClaimed ? 0.6 : 1)
        .accessibilityElement(children: .combine)
        .accessibilityValue(accessibilityValue)
    }

    @ViewBuilder
    private var trailing: some View {
        ClaimSlot(isAdReady: isAdReady) {
            if mission.isClaimed {
                ClaimedMark()
            } else if mission.isComplete {
                ClaimButtons(isAdReady: isAdReady, onClaim: onClaim, onClaimDoubled: onClaimDoubled)
            } else {
                DotImage("dot_ui_lock", scale: 1)
                    .opacity(0.5)
                    .accessibilityHidden(true)
            }
        }
    }

    /// Gold tag hanging off the corner, so a finished mission cannot be missed.
    private var readyFlag: some View {
        Text(String(localized: "dot.mission.done"))
            .dotText(.caption, color: DotPalette.ink)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(DotPalette.gold)
            .overlay { Rectangle().strokeBorder(DotPalette.ink, lineWidth: DotTheme.px) }
            .offset(x: -8, y: -8)
            .accessibilityHidden(true)
    }

    private var accessibilityValue: String {
        if mission.isClaimed { return String(localized: "dot.mission.claimed") }
        if mission.isComplete { return String(localized: "dot.mission.done") }
        return "\(mission.progress)/\(mission.target)"
    }

    static func text(for block: MissionBlock) -> String {
        switch block {
        case .needsRating(let rating):
            String(format: String(localized: "dot.mission.gourmetLocked"), String(format: "%.1f", rating))
        }
    }

    static func icon(_ kind: MissionKind) -> String {
        switch kind {
        case .serveCustomers: "dot_ui_staff"
        case .harvest: "dot_ui_cabbage"
        case .earnCoins: "dot_ui_coin"
        case .cookDishes: "dot_dish_pot_0"
        case .triggerFever: "dot_ui_fever"
        case .serveGourmets: "dot_ui_star"
        }
    }

    static func title(_ mission: Mission) -> String {
        let n = mission.target
        switch mission.kind {
        case .serveCustomers: return String(format: String(localized: "dot.mission.serve"), n)
        case .harvest: return String(format: String(localized: "dot.mission.harvest"), n)
        case .earnCoins: return String(format: String(localized: "dot.mission.earn"), CoinFormat.string(Double(n)))
        case .cookDishes: return String(format: String(localized: "dot.mission.cook"), n)
        case .triggerFever: return String(format: String(localized: "dot.mission.fever"), n)
        case .serveGourmets: return String(format: String(localized: "dot.mission.gourmet"), n)
        }
    }
}

// MARK: - Daily bonus

/// The fourth row: finish all of today's missions for twice a single reward (scaled by streak).
private struct BonusRow: View {
    let reward: Double
    let isReady: Bool
    let isClaimed: Bool
    let done: Int
    let total: Int
    let streakMultiplier: Double
    let isAdReady: Bool
    let onClaim: () -> Void
    let onClaimDoubled: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            DotImage("dot_ui_mission", scale: 2)
            VStack(alignment: .leading, spacing: 4) {
                Text(String(localized: "dot.mission.bonus.title")).dotText(.bold)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 6) {
                    DotProgressBar(value: Double(done) / Double(max(total, 1)), tint: isReady || isClaimed ? .gold : .leaf)
                    Text("\(done)/\(total)").dotText(.caption, color: DotPalette.textSecondary).fixedSize()
                }
                HStack(spacing: 4) {
                    DotImage("dot_ui_coin", scale: 1)
                    Text(CoinFormat.string(reward)).dotText(.bold, color: DotPalette.goldDark)
                    if streakMultiplier > 1 {
                        Text(String(format: String(localized: "dot.mission.bonus.streak"),
                                    StreakCard.multText(streakMultiplier)))
                            .dotText(.caption, color: DotPalette.ink)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(DotPalette.goldLight)
                            .overlay { Rectangle().strokeBorder(DotPalette.ink, lineWidth: 1) }
                    }
                }
            }
            ClaimSlot(isAdReady: isAdReady) {
                if isClaimed {
                    ClaimedMark()
                } else if isReady {
                    ClaimButtons(isAdReady: isAdReady, onClaim: onClaim, onClaimDoubled: onClaimDoubled)
                } else {
                    DotImage("dot_ui_lock", scale: 1).opacity(0.5).accessibilityHidden(true)
                }
            }
        }
        .dotPanel(.light, padding: EdgeInsets(top: 10, leading: 10, bottom: 10, trailing: 10))
        .opacity(isClaimed ? 0.6 : 1)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Extra mission offer

/// Shown after today's daily bonus is claimed: unlock one bonus mission via ad now or free after cooldown.
private struct ExtraMissionOfferRow: View {
    let cooldownRemaining: (Date) -> TimeInterval
    let isAdReady: Bool
    let onUnlockFree: () -> Void
    let onUnlockAd: () -> Void

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let remaining = cooldownRemaining(context.date)
            let isFree = remaining <= 0
            HStack(alignment: .center, spacing: 10) {
                DotImage("dot_ui_star", scale: 2)
                VStack(alignment: .leading, spacing: 4) {
                    Text(String(localized: "dot.mission.extra.title")).dotText(.bold)
                        .fixedSize(horizontal: false, vertical: true)
                    if isFree {
                        Text(String(localized: "dot.mission.extra.ready"))
                            .dotText(.caption, color: DotPalette.leafDark)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text(String(format: String(localized: "dot.mission.extra.wait"),
                                    Self.cooldownText(remaining)))
                            .dotText(.caption, color: DotPalette.textSecondary)
                            .monospacedDigit()
                    }
                }
                Spacer(minLength: 4)
                if isFree {
                    Button(action: onUnlockFree) {
                        Text(String(localized: "dot.mission.extra.start")).frame(minWidth: 44)
                    }
                    .buttonStyle(.dot)
                } else {
                    Button(action: onUnlockAd) {
                        if isAdReady {
                            DotAdLabel(text: String(localized: "dot.mission.extra.ad"))
                        } else {
                            Text(String(localized: "dot.ad.loading")).font(.dot(.caption))
                        }
                    }
                    .buttonStyle(.dotCompact)
                    .disabled(!isAdReady)
                    .accessibilityLabel(DotAdText.accessibility(String(localized: "dot.mission.extra.ad.accessibility")))
                }
            }
            .dotPanel(.light, padding: EdgeInsets(top: 10, leading: 10, bottom: 10, trailing: 10))
        }
    }

    static func cooldownText(_ seconds: TimeInterval) -> String {
        let total = max(1, Int(ceil(seconds)))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

// MARK: - 7-day streak

private struct StreakCard: View {
    let streakCount: Int
    let currentStreakDay: Int
    let isBonusClaimed: Bool

    private var completedDays: Int { min(streakCount, MissionSystem.maxStreakDays) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                DotImage("dot_ui_star", scale: 1)
                Text(String(localized: "dot.mission.streak.title")).dotText(.bold)
                Spacer()
                Text(String(format: String(localized: "dot.mission.streak.count"),
                            completedDays, MissionSystem.maxStreakDays))
                    .dotText(.caption, color: DotPalette.goldDark)
            }
            HStack(spacing: 4) {
                ForEach(1...MissionSystem.maxStreakDays, id: \.self) { day in
                    dayCell(day)
                }
            }
            Text(footerText)
                .dotText(.caption, color: DotPalette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .dotPanel(.light, padding: EdgeInsets(top: 10, leading: 10, bottom: 10, trailing: 10))
        .accessibilityElement(children: .combine)
    }

    private func dayCell(_ day: Int) -> some View {
        let mult = MissionSystem.streakMultiplier(forDay: day)
        let isDone = day <= completedDays
        let isToday = !isBonusClaimed && day == currentStreakDay
        let fill: Color = isDone ? DotPalette.gold : (isToday ? DotPalette.leafPale : DotPalette.paper)
        let border: Color = isToday ? DotPalette.leafDark : DotPalette.ink
        return VStack(spacing: 2) {
            Text("\(day)")
                .dotText(.caption, color: isDone ? DotPalette.ink : (isToday ? DotPalette.leafDeep : DotPalette.textSecondary))
            Text(Self.multText(mult))
                .dotText(.caption, color: isDone ? DotPalette.ink : (day == MissionSystem.maxStreakDays ? DotPalette.goldDark : DotPalette.textSecondary))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
        .background(fill)
        .overlay { Rectangle().strokeBorder(border, lineWidth: DotTheme.px) }
    }

    private var footerText: String {
        if isBonusClaimed {
            if streakCount >= MissionSystem.maxStreakDays {
                return String(localized: "dot.mission.streak.max")
            }
            let nextMult = MissionSystem.streakMultiplier(forDay: streakCount + 1)
            return String(format: String(localized: "dot.mission.streak.tomorrow"), Self.multText(nextMult))
        }
        let todayMult = MissionSystem.streakMultiplier(forDay: currentStreakDay)
        return String(format: String(localized: "dot.mission.streak.today"),
                      currentStreakDay, Self.multText(todayMult))
    }

    static func multText(_ mult: Double) -> String {
        mult == mult.rounded() ? "x\(Int(mult))" : String(format: "x%.1f", mult)
    }
}

// MARK: - Countdown

/// "New missions in 5h 10m": missions reset at local midnight. Under an hour it is minutes only.
private struct MissionCountdown: View {
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            HStack(spacing: 6) {
                DotImage("dot_ui_clock", scale: 1)
                Text(Self.text(from: context.date)).dotText(.body, color: DotPalette.soilDark).monospacedDigit()
            }
            .accessibilityElement(children: .combine)
        }
    }

    static func text(from now: Date, calendar: Calendar = .current) -> String {
        let midnight = calendar.nextDate(after: now, matching: DateComponents(hour: 0, minute: 0, second: 0),
                                         matchingPolicy: .nextTime) ?? now
        let minutes = max(0, Int(midnight.timeIntervalSince(now))) / 60
        if minutes >= 60 {
            return String(format: String(localized: "dot.mission.countdown.hm"), minutes / 60, minutes % 60)
        }
        return String(format: String(localized: "dot.mission.countdown.m"), max(minutes, 1))
    }
}

// MARK: - Claim slot

/// The trailing cell of a mission card. It always measures as the claim buttons do, whatever it
/// shows: a claimed or still-locked card keeps its height, so the cards below never slide under a
/// finger that was already on its way to their claim button.
private struct ClaimSlot<Content: View>: View {
    let isAdReady: Bool
    @ViewBuilder let content: Content

    var body: some View {
        ZStack {
            ClaimButtons(isAdReady: isAdReady, onClaim: {}, onClaimDoubled: {})
                .hidden()
                .accessibilityHidden(true)
            content
        }
    }
}

private struct ClaimedMark: View {
    var body: some View {
        VStack(spacing: 2) {
            DotImage("dot_ui_check", scale: 2)
            Text(String(localized: "dot.mission.claimed")).dotText(.caption, color: DotPalette.leafDark)
        }
    }
}

// MARK: - Claim buttons

/// "받기" pays the reward; "AD 2배" pays it twice after an ad. Both stay available: the ad is a choice.
private struct ClaimButtons: View {
    let isAdReady: Bool
    let onClaim: () -> Void
    let onClaimDoubled: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Button(action: onClaim) { Text(String(localized: "dot.mission.claim")).frame(minWidth: 44) }
                .buttonStyle(.dot)
            Button(action: onClaimDoubled) {
                if isAdReady {
                    DotAdLabel(text: String(localized: "dot.ad.mission.double"))
                } else {
                    Text(String(localized: "dot.ad.loading")).font(.dot(.caption))
                }
            }
            .buttonStyle(.dotCompact)
            .disabled(!isAdReady)
            .accessibilityLabel(DotAdText.accessibility(String(localized: "dot.ad.mission.accessibility")))
        }
    }
}
