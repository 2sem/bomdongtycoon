import UIKit
import GameCore

/// Centralized haptic feedback helper. Every haptic in GameUI and App routes through here so
/// turning off the haptics setting silences all vibration cleanly.
@MainActor
public enum DotHaptics {
    private static let lightImpact = UIImpactFeedbackGenerator(style: .light)
    private static let notifier = UINotificationFeedbackGenerator()

    public static var isEnabled: Bool {
        get { GameSettingsStore().isHapticsEnabled }
        set { GameSettingsStore().isHapticsEnabled = newValue }
    }

    public static func light() {
        guard isEnabled else { return }
        lightImpact.impactOccurred()
    }

    public static func success() {
        guard isEnabled else { return }
        notifier.notificationOccurred(.success)
    }

    public static func warning() {
        guard isEnabled else { return }
        notifier.notificationOccurred(.warning)
    }

    public static func error() {
        guard isEnabled else { return }
        notifier.notificationOccurred(.error)
    }
}
