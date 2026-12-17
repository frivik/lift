import HealthKit
import SwiftUI
import WatchKit

@main
struct FrivikLiftWatchApp: App {
    @WKApplicationDelegateAdaptor(WatchAppDelegate.self) private var delegate
    @Environment(\.scenePhase) private var scenePhase
    private let store = WatchStore.shared

    init() {
        WatchStore.shared.activate()
    }

    var body: some Scene {
        WindowGroup {
            WatchRootView()
                .environment(store)
                .environment(WorkoutSession.shared)
                .tint(WatchTheme.accent)
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            WorkoutSession.shared.allowRetry()
            store.requestState()
            Task { await store.reconcileSession() }
        }
    }
}

final class WatchAppDelegate: NSObject, WKApplicationDelegate {
    /// The iPhone app opened Frivik Lift because a workout started there.
    func handle(_ workoutConfiguration: HKWorkoutConfiguration) {
        Task { @MainActor in
            let store = WatchStore.shared
            store.activate()
            store.page = 1
            WorkoutSession.shared.allowRetry()
            let workout = store.state?.workout
            await WorkoutSession.shared.start(workoutID: workout?.id, startDate: workout?.startedAt)
            store.requestState()
        }
    }

    /// The watch app quit during a workout; pick the session back up.
    func handleActiveWorkoutRecovery() {
        Task { @MainActor in
            WatchStore.shared.activate()
            await WorkoutSession.shared.recover()
        }
    }
}

enum WatchTheme {
    static let accent = Color(red: 1.00, green: 0.478, blue: 0.271)  // FF7A45, the icon's sunrise sky
}
