import SwiftUI
import SwiftData

struct RootView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.modelContext) private var context

    var body: some View {
        // Read the observed properties here so SwiftUI tracks them; a binding alone
        // passed to `fullScreenCover`/`TabView` does not register the dependency.
        @Bindable var appState = appState
        let _ = appState.presentedWorkout
        let _ = appState.summary
        let _ = appState.tab
        TabView(selection: $appState.tab) {
            TrainView()
                .tabItem { Label("Train", systemImage: "dumbbell.fill") }
                .tag(AppTab.train)
            HistoryView()
                .tabItem { Label("History", systemImage: "clock.arrow.circlepath") }
                .tag(AppTab.history)
            ExerciseLibraryView()
                .tabItem { Label("Exercises", systemImage: "books.vertical.fill") }
                .tag(AppTab.exercises)
            ProgressDashboardView()
                .tabItem { Label("Progress", systemImage: "chart.line.uptrend.xyaxis") }
                .tag(AppTab.progress)
            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape.fill") }
                .tag(AppTab.settings)
        }
        .saveWarning()
        .sheet(item: $appState.summary) { WorkoutSummary(workout: $0) }
        .fullScreenCover(item: $appState.presentedWorkout, onDismiss: {
            appState.summary = appState.afterDismissal
            appState.afterDismissal = nil
        }) { workout in
            ActiveWorkoutView(workout: workout)
                .environment(appState)
        }
        .onChange(of: scenePhase) { _, phase in
            // Persist an in-progress workout before the app can be suspended or killed.
            if phase != .active {
                context.saveReportingErrors()
            } else {
                WatchBridge.shared.scheduleSync()
            }
        }
    }
}
