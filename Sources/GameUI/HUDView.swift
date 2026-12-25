import SwiftUI
import GameCore

/// The top HUD: coins, rating, goal, settings button, then the shop status strip and weather/payday chips.
public struct HUDView: View {
    @Binding var showUpgrades: Bool
    @Binding var showStaff: Bool
    @Binding var staffTab: StaffTab
    @Binding var showPrestige: Bool
    @Binding var showStats: Bool
    @Binding var showSettings: Bool
    let onCoinCenterChange: (CGPoint) -> Void
    let showsRenewalChip: Bool
    let onRenewalTap: () -> Void
    @EnvironmentObject private var store: GameStore
    @Environment(\.dotPlaySound) private var play

    public init(showUpgrades: Binding<Bool>, showStaff: Binding<Bool>, staffTab: Binding<StaffTab>,
                showPrestige: Binding<Bool>, showStats: Binding<Bool>,
                showSettings: Binding<Bool> = .constant(false),
                showsRenewalChip: Bool = false, onRenewalTap: @escaping () -> Void = {},
                onCoinCenterChange: @escaping (CGPoint) -> Void) {
        self.showsRenewalChip = showsRenewalChip
        self.onRenewalTap = onRenewalTap
        self._showUpgrades = showUpgrades
        self._showStaff = showStaff
        self._staffTab = staffTab
        self._showPrestige = showPrestige
        self._showStats = showStats
        self._showSettings = showSettings
        self.onCoinCenterChange = onCoinCenterChange
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            // The goal pill is the only flexible item, so it is what shrinks to its compact text.
            HStack(alignment: .center, spacing: 6) {
                CoinBadge(onCenterChange: onCoinCenterChange).fixedSize()
                ratingButton
                if showsRenewalChip, store.isRenewalAvailable { RenewalChip(onTap: onRenewalTap) }
                LegacyChip()
                Spacer(minLength: 0)
                GoalProgressBar(showUpgrades: $showUpgrades, showStaff: $showStaff, staffTab: $staffTab,
                                showPrestige: $showPrestige)
                settingsButton
            }
            HStack(alignment: .top, spacing: 6) {
                ShopStatusStrip()
                PaydayChip().fixedSize()
                WeatherChip().fixedSize()
                RushChip()
            }
        }
        .padding(.horizontal, 8)
        .padding(.top, 2)
    }

    /// The 44 pt frame is the tap target only: the row is already 44 pt tall (goal pill).
    private var ratingButton: some View {
        Button { showStats = true } label: {
            RatingBadge()
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .fixedSize()
        .accessibilityLabel(String(format: String(localized: "stats.rating.accessibility"),
                                   String(format: "%.1f", store.progress.rating)))
        .accessibilityHint(String(localized: "stats.rating.hint"))
    }

    /// One-tap settings entry in the top-right HUD corner.
    private var settingsButton: some View {
        Button {
            play(.tap)
            showSettings = true
        } label: {
            DotImage("dot_ui_settings", scale: 1)
                .dotPanel(padding: EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
                .frame(minWidth: 36, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .fixedSize()
        .accessibilityLabel(String(localized: "dot.settings.title"))
        .accessibilityHint(String(localized: "dot.settings.hint"))
    }
}
