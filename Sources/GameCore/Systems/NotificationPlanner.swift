import Foundation

/// A single local notification to schedule when the app enters the background.
public struct ScheduledNotification: Equatable {
    public enum Kind: String, Equatable {
        case offlineCap = "bomdong.offline.cap"
        case newMissions = "bomdong.missions.new"
    }

    public enum Trigger: Equatable {
        case timeInterval(TimeInterval)
        case dateComponents(DateComponents)
    }

    public let kind: Kind
    public let titleKey: String
    public let bodyKey: String
    public let trigger: Trigger
    public let fireDate: Date

    public var identifier: String { kind.rawValue }

    public init(kind: Kind, titleKey: String, bodyKey: String, trigger: Trigger, fireDate: Date) {
        self.kind = kind
        self.titleKey = titleKey
        self.bodyKey = bodyKey
        self.trigger = trigger
        self.fireDate = fireDate
    }
}

/// Pure planner for state-based local notifications.
public enum NotificationPlanner {
    public static let maxPendingRequests = 2
    public static let morningHour = 9
    public static let minimumLeadSeconds: TimeInterval = 60

    public static func plan(
        progress: PlayerProgress,
        missionState: MissionState,
        offlineEarningsPending: Bool = false,
        now: Date,
        calendar: Calendar = .current,
        maxOfflineHours: Double = GameStore.maxOfflineHours
    ) -> [ScheduledNotification] {
        guard !progress.isFirstLaunch, progress.isShopNameSet else { return [] }

        var planned: [ScheduledNotification] = []

        if progress.earningRate > 0 {
            let capSeconds = maxOfflineHours * 3600
            let elapsed: TimeInterval
            if offlineEarningsPending, let lastActive = progress.lastActiveDate {
                elapsed = max(0, now.timeIntervalSince(lastActive))
            } else {
                elapsed = 0
            }
            let remaining = capSeconds - elapsed
            if remaining >= minimumLeadSeconds {
                planned.append(ScheduledNotification(
                    kind: .offlineCap,
                    titleKey: "dot.notif.offlineCap.title",
                    bodyKey: "dot.notif.offlineCap.body",
                    trigger: .timeInterval(remaining),
                    fireDate: now.addingTimeInterval(remaining)
                ))
            }
        }

        let missionsTouched = missionState.isBonusClaimed
            || missionState.missions.contains { $0.progress > 0 || $0.isClaimed }
        if missionsTouched,
           let tomorrowStart = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)),
           let fireDate = calendar.date(bySettingHour: morningHour, minute: 0, second: 0, of: tomorrowStart),
           fireDate.timeIntervalSince(now) >= minimumLeadSeconds {
            let components = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: fireDate)
            planned.append(ScheduledNotification(
                kind: .newMissions,
                titleKey: "dot.notif.newMissions.title",
                bodyKey: "dot.notif.newMissions.body",
                trigger: .dateComponents(components),
                fireDate: fireDate
            ))
        }

        return Array(planned.prefix(maxPendingRequests))
    }
}
