import FirebaseAnalytics
import Foundation
import GameCore

enum GameAnalytics {
    static func configure() {
        Analytics.setAnalyticsCollectionEnabled(!DotDebug.suppressesAnalytics)
    }

    static func log(_ event: AnalyticsEvent) {
        guard !DotDebug.suppressesAnalytics else { return }
        Analytics.logEvent(event.name, parameters: event.parameters)
        #if DEBUG
        NSLog("[Analytics] %@ %@", event.name, String(describing: event.parameters))
        #endif
    }
}
