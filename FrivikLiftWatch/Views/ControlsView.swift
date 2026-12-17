import SwiftUI

/// Left page: end the workout, add a set, and the workout's totals.
struct ControlsView: View {
    let workout: WatchWorkout

    @Environment(WatchStore.self) private var store
    @Environment(WorkoutSession.self) private var session
    @State private var confirmEnd = false

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                Text(workout.startedAt, style: .timer)
                    .font(.system(.title3, design: .rounded).weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.yellow)
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack {
                    Label(String(localized: "\(workout.completedWorkingSets) sets"), systemImage: "checkmark.circle")
                    Spacer()
                    if let kcal = session.activeKcal {
                        Text("\(Int(kcal.rounded())) kcal")
                    }
                }
                .font(.caption2)
                .foregroundStyle(.secondary)

                Button(role: .destructive) {
                    confirmEnd = true
                } label: {
                    Label("End Workout", systemImage: "xmark")
                        .frame(maxWidth: .infinity)
                }
                .tint(.red)

                if let exercise = currentExercise {
                    Button {
                        store.addSet(to: exercise)
                        store.page = 1
                    } label: {
                        Label("Add Set", systemImage: "plus")
                            .frame(maxWidth: .infinity)
                    }
                }

                if !store.isReachable {
                    Label("iPhone not connected. Your sets are sent when it's back.", systemImage: "iphone.slash")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .padding(.top, 4)
                }
            }
        }
        .confirmationDialog("End workout?", isPresented: $confirmEnd, titleVisibility: .visible) {
            Button("End Workout", role: .destructive) { store.finishWorkout() }
            Button("Keep Training", role: .cancel) {}
        } message: {
            if workout.hasCompletedSets {
                Text("Unchecked sets are removed and the workout is saved.")
            } else {
                Text("No sets are checked off yet, so this workout will be discarded.")
            }
        }
    }

    /// The exercise of the set to do now (or the last one).
    private var currentExercise: WatchExercise? {
        if let position = store.currentPosition(in: workout) {
            return workout.exercises[position.exerciseIndex]
        }
        return workout.exercises.last
    }
}

/// Right page: every exercise with its sets. Tap a set to do it next; swipe to undo one.
struct ExerciseListView: View {
    let workout: WatchWorkout
    @Environment(WatchStore.self) private var store

    var body: some View {
        List {
            ForEach(workout.exercises) { exercise in
                NavigationLink {
                    ExerciseSetsView(exerciseID: exercise.id)
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            if let letter = exercise.supersetLetter {
                                Text("Superset \(letter)")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(WatchTheme.accent)
                            }
                            Text(exercise.name)
                                .font(.footnote.weight(.semibold))
                                .lineLimit(2)
                            Text(progress(exercise))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 2)
                        if !exercise.sets.isEmpty, exercise.sets.allSatisfy(\.isCompleted) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                        }
                    }
                }
            }
        }
    }

    private func progress(_ exercise: WatchExercise) -> String {
        let working = exercise.sets.filter { !$0.isWarmup }
        let done = working.filter(\.isCompleted).count
        return "\(done)/\(working.count)"
    }
}

private struct ExerciseSetsView: View {
    let exerciseID: String
    @Environment(WatchStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        if let exercise = store.workout?.exercises.first(where: { $0.id == exerciseID }) {
            List {
                if let advice = exercise.advice {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(advice)
                            .font(.footnote.weight(.semibold))
                        if let detail = exercise.adviceDetail {
                            Text(detail)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .listRowBackground(Color.clear)
                }
                ForEach(exercise.sets) { set in
                    Button {
                        guard !set.isCompleted else { return }
                        store.selectedSetID = set.id
                        store.page = 1
                        dismiss()
                    } label: {
                        HStack {
                            Text(set.label)
                                .font(.footnote.weight(.bold))
                                .foregroundStyle(set.isWarmup ? Color.orange : Color.primary)
                                .frame(width: 22)
                            Text(WatchFormat.set(set, in: exercise, unit: store.unitSymbol, pounds: store.isPounds))
                                .font(.footnote)
                                .foregroundStyle(set.isCompleted ? Color.primary : Color.secondary)
                            Spacer(minLength: 2)
                            if set.isCompleted {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(.green)
                            }
                        }
                    }
                    .swipeActions {
                        if set.isCompleted {
                            Button("Undo") { store.uncompleteSet(set) }
                                .tint(.orange)
                        }
                    }
                }
                Button {
                    store.addSet(to: exercise)
                } label: {
                    Label("Add Set", systemImage: "plus")
                }
            }
            .navigationTitle(exercise.name)
        } else {
            ProgressView()
        }
    }
}
