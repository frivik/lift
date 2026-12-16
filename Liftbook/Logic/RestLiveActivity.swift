import ActivityKit
import Foundation

/// Mirrors the rest timer as a Live Activity (Lock Screen and Dynamic Island).
@MainActor
enum RestLiveActivity {
    private static var current: Activity<RestTimerAttributes>?

    private static var isEnabled: Bool {
        let defaults = UserDefaults.standard
        let wanted = defaults.object(forKey: SettingsKey.liveActivity) == nil ? Defaults.liveActivity : defaults.bool(forKey: SettingsKey.liveActivity)
        return wanted && ActivityAuthorizationInfo().areActivitiesEnabled
    }

    static func start(title: String, start: Date, end: Date) {
        guard isEnabled else { return }
        let state = RestTimerAttributes.ContentState(startDate: start, endDate: end)
        let content = ActivityContent(state: state, staleDate: end)
        if let current, current.activityState == .active, current.attributes.title == title {
            Task { await current.update(content) }
            return
        }
        endAll()
        current = try? Activity.request(attributes: RestTimerAttributes(title: title), content: content, pushType: nil)
    }

    static func update(start: Date, end: Date) {
        guard let current else { return }
        let content = ActivityContent(state: RestTimerAttributes.ContentState(startDate: start, endDate: end), staleDate: end)
        Task { await current.update(content) }
    }

    /// Ends every rest-timer activity, including ones left over from an earlier launch.
    static func endAll() {
        current = nil
        let activities = Activity<RestTimerAttributes>.activities
        guard !activities.isEmpty else { return }
        Task {
            for activity in activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }
}
