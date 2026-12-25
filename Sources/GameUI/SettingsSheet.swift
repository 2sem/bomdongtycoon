import SwiftUI
import GameCore

/// Audio and haptics preferences, reachable in one tap from the HUD corner.
public struct SettingsSheet: View {
    @Binding public var isPresented: Bool
    @Environment(\.dotPlaySound) private var play

    @AppStorage(GameSettings.bgmEnabledKey) private var isBgmOn = GameSettings.defaultBgmEnabled
    @AppStorage(GameSettings.bgmVolumeKey) private var bgmVolume = GameSettings.defaultBgmVolume
    @AppStorage(GameSettings.bgmTrackKey) private var bgmTrackRaw = GameSettings.defaultBgmTrack.rawValue
    @AppStorage(GameSettings.sfxEnabledKey) private var isSfxOn = GameSettings.defaultSfxEnabled
    @AppStorage(GameSettings.sfxVolumeKey) private var sfxVolume = GameSettings.defaultSfxVolume
    @AppStorage(GameSettings.hapticsEnabledKey) private var isHapticsOn = GameSettings.defaultHapticsEnabled

    public init(isPresented: Binding<Bool>) {
        self._isPresented = isPresented
    }

    private var selectedTrack: BGMTrack {
        BGMTrack(rawValue: bgmTrackRaw) ?? GameSettings.defaultBgmTrack
    }

    public var body: some View {
        DotSheet(title: String(localized: "dot.settings.title"), onClose: { isPresented = false }) {
            DotScroll {
                audioSection
                feedbackSection
            }
        }
    }

    // MARK: - Sections

    private var audioSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            DotSectionHeader(String(localized: "dot.settings.section.audio"))

            VStack(spacing: 8) {
                toggleRow(
                    icon: "dot_ui_music",
                    title: String(localized: "dot.settings.bgm"),
                    isOn: $isBgmOn,
                    onToggle: { play(.tap) }
                )
                volumeRow(
                    label: String(localized: "dot.settings.volume"),
                    value: $bgmVolume,
                    tint: .gold,
                    isEnabled: isBgmOn
                )
                trackPickerRow
            }
            .dotPanel()

            VStack(spacing: 8) {
                toggleRow(
                    icon: isSfxOn ? "dot_ui_sound_on" : "dot_ui_sound_off",
                    title: String(localized: "dot.settings.sfx"),
                    isOn: $isSfxOn,
                    onToggle: { if isSfxOn { play(.tap) } }
                )
                volumeRow(
                    label: String(localized: "dot.settings.volume"),
                    value: $sfxVolume,
                    tint: .leaf,
                    isEnabled: isSfxOn,
                    onCommit: { play(.tap) }
                )
            }
            .dotPanel()
        }
    }

    private var feedbackSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            DotSectionHeader(String(localized: "dot.settings.section.feedback"))

            VStack(spacing: 0) {
                toggleRow(
                    icon: "dot_ui_haptics",
                    title: String(localized: "dot.settings.haptics"),
                    isOn: $isHapticsOn,
                    onToggle: {
                        play(.tap)
                        if isHapticsOn { DotHaptics.light() }
                    }
                )
            }
            .dotPanel()
        }
    }

    // MARK: - Controls

    private func toggleRow(icon: String, title: String, isOn: Binding<Bool>,
                           onToggle: @escaping () -> Void = {}) -> some View {
        Button {
            isOn.wrappedValue.toggle()
            onToggle()
        } label: {
            HStack(spacing: 8) {
                DotImage(icon, scale: 2)
                Text(title).dotText(.bold)
                Spacer(minLength: 0)
                statusPill(isOn: isOn.wrappedValue)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(isOn.wrappedValue ? String(localized: "dot.settings.on") : String(localized: "dot.settings.off"))
        .accessibilityAddTraits(.isToggle)
    }

    private func statusPill(isOn: Bool) -> some View {
        Text(isOn ? String(localized: "dot.settings.on") : String(localized: "dot.settings.off"))
            .dotText(.bold, color: DotPalette.paper, shadow: true)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(isOn ? DotPalette.leafDark : DotPalette.redDark)
            .overlay { Rectangle().strokeBorder(DotPalette.ink, lineWidth: DotTheme.px) }
    }

    private func volumeRow(label: String, value: Binding<Double>, tint: DotProgressBar.Tint,
                           isEnabled: Bool, onCommit: @escaping () -> Void = {}) -> some View {
        let percent = Int((GameSettings.clampedVolume(value.wrappedValue) * 100).rounded())
        return HStack(spacing: 8) {
            Text(label)
                .dotText(.caption, color: DotPalette.textSecondary)
                .frame(width: 44, alignment: .leading)
            DotVolumeSlider(value: value, tint: tint, isEnabled: isEnabled, onCommit: onCommit)
            Text("\(percent)%")
                .dotText(.caption, color: isEnabled ? DotPalette.ink : DotPalette.grey)
                .monospacedDigit()
                .frame(width: 36, alignment: .trailing)
        }
        .opacity(isEnabled ? 1 : 0.5)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue("\(percent)%")
        .accessibilityAdjustableAction { direction in
            guard isEnabled else { return }
            let delta = direction == .increment ? 0.1 : -0.1
            value.wrappedValue = GameSettings.clampedVolume((value.wrappedValue + delta).rounded(toStep: 0.05))
            onCommit()
        }
    }

    private var trackPickerRow: some View {
        HStack(spacing: 8) {
            Text(String(localized: "dot.settings.bgm.track"))
                .dotText(.caption, color: DotPalette.textSecondary)
                .frame(width: 44, alignment: .leading)
            HStack(spacing: 6) {
                ForEach(BGMTrack.allCases) { track in
                    let isSelected = selectedTrack == track
                    Button {
                        bgmTrackRaw = track.rawValue
                        play(.tap)
                    } label: {
                        Text(String(localized: String.LocalizationValue(track.titleKey)))
                            .dotText(.caption, color: isSelected ? DotPalette.paper : DotPalette.ink, shadow: isSelected)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .frame(maxWidth: .infinity, minHeight: 34)
                            .background(isSelected ? DotPalette.plum : DotPalette.paper)
                            .overlay {
                                Rectangle().strokeBorder(isSelected ? DotPalette.ink : DotPalette.soilLight,
                                                         lineWidth: DotTheme.px)
                            }
                    }
                    .buttonStyle(.plain)
                    .disabled(!isBgmOn)
                    .accessibilityAddTraits(isSelected ? [.isSelected] : [])
                }
            }
        }
        .opacity(isBgmOn ? 1 : 0.5)
    }
}

/// Interactive pixel-art volume slider built over `DotProgressBar`.
private struct DotVolumeSlider: View {
    @Binding var value: Double
    let tint: DotProgressBar.Tint
    let isEnabled: Bool
    let onCommit: () -> Void

    var body: some View {
        let px = DotTheme.px
        let clamped = GameSettings.clampedVolume(value)
        GeometryReader { geo in
            let trackWidth = max(1, geo.size.width)
            let thumbSize = 9 * px
            let usable = max(1, trackWidth - thumbSize)
            let thumbX = ((usable * clamped) / px).rounded() * px

            ZStack(alignment: .leading) {
                DotProgressBar(value: clamped, tint: isEnabled ? tint : .flat(DotPalette.grey))
                Rectangle()
                    .fill(isEnabled ? DotPalette.paper : DotPalette.greyLight)
                    .frame(width: thumbSize, height: thumbSize)
                    .overlay { Rectangle().strokeBorder(DotPalette.ink, lineWidth: px) }
                    .offset(x: thumbX)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        guard isEnabled else { return }
                        let fraction = (drag.location.x - thumbSize / 2) / usable
                        value = GameSettings.clampedVolume(fraction).rounded(toStep: 0.05)
                    }
                    .onEnded { _ in
                        guard isEnabled else { return }
                        onCommit()
                    }
            )
        }
        .frame(height: 32)
    }
}

private extension Double {
    func rounded(toStep step: Double) -> Double {
        (self / step).rounded() * step
    }
}
