import SwiftUI
import SwiftData

struct WorkoutSummary: View {
    let workout: Workout
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.unit) private var unit: WeightUnit = .localeDefault

    private var hasRecord: Bool {
        workout.allExercises.contains { entry in
            guard let exercise = entry.exercise else { return false }
            let history = ExerciseHistoryContext.build(for: exercise, before: workout.startedAt, settings: .current)
            return entry.completedWorkingSets.contains { set in
                if history.bestE1RM > 0 { return set.estimatedOneRepMax > history.bestE1RM + 0.01 }
                return set.effectiveLoadKg == 0 && history.bestUnloadedReps > 0 && set.reps > history.bestUnloadedReps
            }
        }
    }

    private var comparison: Double? {
        guard let previous = workout.routine?.workouts?.filter({
            $0.endedAt != nil && $0.startedAt < workout.startedAt
        }).max(by: { $0.startedAt < $1.startedAt }), previous.volumeKg > 0 else { return nil }
        return workout.volumeKg / previous.volumeKg - 1
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 10) {
                            Text([workout.name, Fmt.duration(workout.duration)]
                                .filter { !$0.isEmpty }.joined(separator: " · "))
                                .font(.subheadline.weight(.medium)).foregroundStyle(.white.opacity(0.8))
                            HStack(spacing: 18) {
                                metric("Sets", "\(workout.completedWorkingSets.count)")
                                metric("Volume", Fmt.weight(workout.volumeKg, unit))
                            }
                            if let comparison {
                                LabeledContent("Volume vs. last routine", value: comparison.formatted(.percent.precision(.fractionLength(1)).sign(strategy: .always())))
                                    .font(.caption)
                            }
                        }
                        Spacer(minLength: 0)
                        BayTile(time: .sunrise, sparkles: hasRecord, size: 84)
                    }
                    .foregroundStyle(.white).padding(18)
                    .background(Theme.workoutGradient, in: RoundedRectangle(cornerRadius: 24))
                    Text("Next session").font(.title3.bold()).padding(.top, 6)
                    ForEach(workout.orderedExercises) { entry in
                        if let exercise = entry.exercise, !entry.completedWorkingSets.isEmpty {
                            let history = ExerciseHistoryContext.build(for: exercise, before: nil, settings: .current)
                            let sessions = ProgressionEngine.sessions(for: exercise)
                            let best = sessions.filter { $0.date < workout.startedAt }.map(\.bestE1RM).max() ?? 0
                            VStack(alignment: .leading, spacing: 12) {
                                HStack {
                                    ExerciseIcon(exercise: exercise, size: 36)
                                    Text(exercise.displayName).font(.headline)
                                }
                                VStack(alignment: .leading, spacing: 5) {
                                    Label(history.recommendation.headline, systemImage: history.recommendation.symbol)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(history.recommendation.tint)
                                    Text(history.recommendation.summary(unit: unit)).font(.subheadline.weight(.medium)).monospacedDigit()
                                }
                                if best > 0, entry.completedWorkingSets.contains(where: { $0.estimatedOneRepMax > best + 0.01 }) {
                                    Label("New estimated 1RM record", systemImage: "trophy.fill").foregroundStyle(.orange)
                                }
                                RestSuggestion(exercise: exercise, sets: entry.completedWorkingSets.map(SetSnapshot.init))
                                ForEach(RIRTrack.series(sessions).filter { $0.points.last?.date == workout.startedAt }) { track in
                                    Divider()
                                    RIRComparison(track: track, unit: unit)
                                }
                            }.frame(maxWidth: .infinity, alignment: .leading).card()
                        }
                    }
                }.padding()
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Workout complete")
            .toolbar { Button("Done") { dismiss() } }
        }
    }

    private func metric(_ title: LocalizedStringKey, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.system(.title2, design: .rounded).bold())
                .lineLimit(1).minimumScaleFactor(0.65)
            Text(title).font(.caption).foregroundStyle(.white.opacity(0.8))
        }
    }
}
