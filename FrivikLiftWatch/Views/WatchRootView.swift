import SwiftUI

struct WatchRootView: View {
    @Environment(WatchStore.self) private var store

    var body: some View {
        NavigationStack {
            if let workout = store.workout {
                WorkoutPagerView(workout: workout)
            } else if store.state == nil {
                ConnectingView()
            } else {
                StartView()
            }
        }
    }
}

/// Shown until the first state from the phone arrives.
private struct ConnectingView: View {
    @Environment(WatchStore.self) private var store

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "iphone.radiowaves.left.and.right")
                .font(.largeTitle)
                .foregroundStyle(WatchTheme.accent)
            Text("Open Frivik Lift on your iPhone to connect.")
                .font(.footnote)
                .multilineTextAlignment(.center)
            ProgressView()
        }
        .padding()
        .onAppear { store.requestState() }
    }
}

/// No workout in progress: start the next routine, another one, or an empty workout.
struct StartView: View {
    @Environment(WatchStore.self) private var store

    var body: some View {
        let routines = store.state?.routines ?? []
        let next = routines.first(where: \.isNext)
        List {
            if let next {
                Button {
                    store.startWorkout(routineID: next.id)
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Up next")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(WatchTheme.accent)
                        Text(next.name)
                            .font(.headline)
                        Text(exerciseCount(next.exerciseCount))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
                .listItemTint(WatchTheme.accent.opacity(0.35))
            }
            let others = routines.filter { !$0.isNext }
            if !others.isEmpty {
                Section("Routines") {
                    ForEach(others) { routine in
                        Button(routine.name) { store.startWorkout(routineID: routine.id) }
                    }
                }
            }
            Section {
                Button {
                    store.startWorkout(routineID: nil)
                } label: {
                    Label("Empty Workout", systemImage: "plus")
                }
            }
        }
        .navigationTitle("Frivik Lift")
        .disabled(store.isStarting)
        .overlay {
            if store.isStarting {
                ProgressView("Starting…")
                    .padding()
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
            }
        }
    }

    private func exerciseCount(_ count: Int) -> String {
        String(localized: "\(count) exercises")
    }
}

/// Heart rate from the workout session, with a beating heart.
struct HeartRateView: View {
    @Environment(WorkoutSession.self) private var session

    var body: some View {
        if session.isRunning {
            HStack(spacing: 2) {
                Image(systemName: "heart.fill")
                    .foregroundStyle(.red)
                    .symbolEffect(.pulse, options: .repeating, isActive: session.heartRate != nil)
                Text(session.heartRate.map { "\(Int($0.rounded()))" } ?? "--")
                    .monospacedDigit()
            }
            .font(.caption.weight(.semibold))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(session.heartRate.map { Text("Heart rate \(Int($0.rounded())) beats per minute") } ?? Text("Heart rate"))
        }
    }
}
