import SwiftUI

/// The workout in progress: swipe left for controls, right for the exercise list.
struct WorkoutPagerView: View {
    let workout: WatchWorkout
    @Environment(WatchStore.self) private var store

    var body: some View {
        @Bindable var store = store
        TabView(selection: $store.page) {
            ControlsView(workout: workout)
                .tag(0)
            CurrentSetPage(workout: workout)
                .tag(1)
            ExerciseListView(workout: workout)
                .tag(2)
        }
        .tabViewStyle(.page)
        .toolbar {
            // Heart rate sits in the corner opposite the clock, like in the Workout app.
            ToolbarItem(placement: .topBarLeading) {
                HeartRateView()
            }
        }
    }
}

/// The set to do now, or the rest countdown between sets.
private struct CurrentSetPage: View {
    let workout: WatchWorkout
    @Environment(WatchStore.self) private var store

    var body: some View {
        let _ = store.restEndedCount
        if workout.isResting(), let start = workout.restStartedAt, let end = workout.restEndsAt {
            RestView(workout: workout, start: start, end: end)
        } else if let position = store.currentPosition(in: workout) {
            let exercise = workout.exercises[position.exerciseIndex]
            SetLoggerView(exercise: exercise, set: exercise.sets[position.setIndex])
                .id(exercise.sets[position.setIndex].id)
        } else {
            AllDoneView(workout: workout)
        }
    }
}

private struct AllDoneView: View {
    let workout: WatchWorkout
    @Environment(WatchStore.self) private var store

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "checkmark.seal.fill")
                .font(.largeTitle)
                .foregroundStyle(.green)
            Text("All sets done")
                .font(.headline)
            Button {
                store.page = 0
            } label: {
                Text("End Workout")
                    .frame(maxWidth: .infinity)
            }
            .tint(WatchTheme.accent)
        }
    }
}
