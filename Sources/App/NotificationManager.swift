import Foundation
import UserNotifications
import GameCore

enum NotificationManager {

    private static let requestLock = NSLock()
    nonisolated(unsafe) private static var isRequesting = false

    /// Asks only while the status is `.notDetermined`, so it is safe to call
    /// from anywhere and never prompts twice. It is asked for after something the
    /// player did (the first return from the background), not on a cold start and
    /// not over an open sheet, so the system alert never interrupts a hire or a tap.
    /// `isRequesting` covers the async gap between reading the status and the
    /// system recording the answer, where two calls would both see
    /// `.notDetermined`.
    static func requestPermissionIfUndetermined() {
        guard !DotDebug.suppressesSystemPrompts else { return }
        requestLock.lock()
        guard !isRequesting else { requestLock.unlock(); return }
        isRequesting = true
        requestLock.unlock()

        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            guard settings.authorizationStatus == .notDetermined else {
                finishRequest()
                return
            }
            center.requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in
                finishRequest()
            }
        }
    }

    private static func finishRequest() {
        requestLock.lock()
        isRequesting = false
        requestLock.unlock()
    }

    /// Replaces pending local notifications with state-based triggers (at most `NotificationPlanner.maxPendingRequests`).
    static func scheduleBackgroundNotifications(_ plans: [ScheduledNotification]) {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()

        for plan in plans.prefix(NotificationPlanner.maxPendingRequests) {
            let content = UNMutableNotificationContent()
            content.title = String(localized: String.LocalizationValue(plan.titleKey))
            content.body = String(localized: String.LocalizationValue(plan.bodyKey))
            content.sound = .default

            let trigger: UNNotificationTrigger
            switch plan.trigger {
            case .timeInterval(let seconds):
                trigger = UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false)
            case .dateComponents(let components):
                trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            }

            let request = UNNotificationRequest(
                identifier: plan.identifier,
                content: content,
                trigger: trigger
            )
            center.add(request)
        }
    }

    static func cancelAll() {
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        UNUserNotificationCenter.current().removeAllDeliveredNotifications()
    }
}
