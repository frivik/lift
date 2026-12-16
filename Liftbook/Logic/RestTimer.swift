import Foundation
import Observation
import UserNotifications

@MainActor
@Observable
final class RestTimer {
    private(set) var startDate: Date?
    private(set) var endDate: Date?
    /// Incremented each time a countdown runs out (drives a haptic).
    private(set) var finishedCount = 0
    @ObservationIgnored private var task: Task<Void, Never>?
    /// Called whenever the countdown starts, changes or stops (keeps the watch in step).
    @ObservationIgnored var onChange: (() -> Void)?

    var isRunning: Bool { endDate != nil }

    func start(seconds: Int, title: String = String(localized: "Rest")) {
        let now = Date.now
        let end = now.addingTimeInterval(TimeInterval(max(seconds, 1)))
        startDate = now
        endDate = end
        schedule()
        RestLiveActivity.start(title: title, start: now, end: end)
        onChange?()
    }

    func adjust(by seconds: TimeInterval) {
        guard let end = endDate else { return }
        let newEnd = end.addingTimeInterval(seconds)
        guard newEnd.timeIntervalSinceNow > 1 else {
            stop()
            return
        }
        endDate = newEnd
        schedule()
        if let startDate { RestLiveActivity.update(start: startDate, end: newEnd) }
        onChange?()
    }

    func stop() {
        let wasRunning = endDate != nil
        task?.cancel()
        task = nil
        startDate = nil
        endDate = nil
        RestNotifier.cancel()
        RestLiveActivity.endAll()
        if wasRunning { onChange?() }
    }

    private func schedule() {
        task?.cancel()
        guard let end = endDate else { return }
        // With a workout running on Apple Watch, the watch taps your wrist when rest is
        // over; a phone notification would be forwarded to the watch as a second alert.
        if WatchBridge.shared.isWatchTracking {
            RestNotifier.cancel()
        } else {
            RestNotifier.schedule(at: end)
        }
        task = Task { [weak self] in
            let delay = end.timeIntervalSinceNow
            if delay > 0 {
                try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            }
            guard !Task.isCancelled else { return }
            self?.finish()
        }
    }

    private func finish() {
        task = nil
        startDate = nil
        endDate = nil
        finishedCount += 1
        RestLiveActivity.endAll()
    }
}

/// Local notification so the rest timer still alerts when the app is in the background.
/// (iOS does not show it while the app is in the foreground; a haptic is used there instead.)
///
/// All calls go through a private serial queue: some `UNUserNotificationCenter` methods
/// (e.g. `removePendingNotificationRequests`) make synchronous XPC calls that can block
/// for a long time, and must never run on the main thread.
enum RestNotifier {
    private static let identifier = "liftbook.rest-timer"
    private static let queue = DispatchQueue(label: "app.liftbook.rest-notifier", qos: .utility)
    /// Only touched on `queue`.
    private static var didRequestAuthorization = false

    static func schedule(at date: Date) {
        let fireDate = date
        queue.async {
            let center = UNUserNotificationCenter.current()
            if !didRequestAuthorization {
                didRequestAuthorization = true
                center.requestAuthorization(options: [.alert, .sound]) { _, _ in }
            }
            center.removePendingNotificationRequests(withIdentifiers: [identifier])
            let content = UNMutableNotificationContent()
            content.title = String(localized: "Rest complete")
            content.body = String(localized: "Time for your next set.")
            content.sound = .default
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, fireDate.timeIntervalSinceNow), repeats: false)
            center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger), withCompletionHandler: nil)
        }
    }

    static func cancel() {
        queue.async {
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [identifier])
        }
    }
}
