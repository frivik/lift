import SwiftUI
import SwiftData

extension WorkoutExercise {
    func setDescription(at index: Int, history: ExerciseHistoryContext?, unit: WeightUnit) -> String? {
        let sets = orderedSets
        guard sets.indices.contains(index), let exercise else { return nil }
        let item = sets[index]
        let suggestion = SetSuggestions.suggestion(for: index, in: sets, history: history, loadType: exercise.loadType)
        let kg = item.isCompleted || item.hasEnteredWeight ? item.weightKg : (suggestion.weightKg ?? 0)
        let reps = item.isCompleted || item.reps > 0 ? item.reps : (suggestion.reps ?? 0)
        let sign = exercise.loadType == .assisted ? "−" : exercise.loadType == .bodyweight ? "+" : ""
        if kg > 0 {
            return sign + Fmt.weight(kg, unit) + (reps > 0 ? " × \(reps)" : "")
        }
        return reps > 0 ? String(localized: "\(reps) reps") : nil
    }

    var nextOpenSet: SetEntry? { orderedSets.first { !$0.isCompleted } }
}

extension Workout {
    /// A manually selected exercise can be ahead of the plan. Finish its block,
    /// then move forward and wrap once to catch any earlier skipped sets.
    func nextExercise(after entry: WorkoutExercise) -> WorkoutExercise? {
        let entries = orderedExercises
        guard let i = entries.firstIndex(of: entry) else { return currentSet?.workoutExercise }
        let block = entry.supersetGroup.map { group in
            entries.filter { $0.supersetGroup == group }
        } ?? [entry]
        if let position = SetOrder.next(groups: block.map(\.supersetGroup),
                                        completed: block.map { $0.orderedSets.map(\.isCompleted) }) {
            return block[position.exercise]
        }
        return (entries.dropFirst(i + 1) + entries.prefix(i)).first { $0.nextOpenSet != nil }
    }
}

struct WorkoutOverview: View {
    @Bindable var workout: Workout
    let unit: WeightUnit
    let histories: [String: ExerciseHistoryContext]
    let select: (WorkoutExercise) -> Void
    let add: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let entries = workout.orderedExercises
        let sets = entries.flatMap(\.allSets)
        let done = sets.filter(\.isCompleted).count
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 14) {
                    VStack(spacing: 14) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(verbatim: "\(done)/\(sets.count)").font(.system(.title, design: .rounded).bold())
                            Text("Sets").font(.subheadline)
                            Spacer()
                            Text(Fmt.exercises(entries.count)).font(.subheadline.weight(.medium))
                        }
                        ProgressView(value: Double(done), total: Double(max(1, sets.count)))
                            .tint(Theme.accentSecondary).background(.white.opacity(0.18), in: Capsule())
                    }
                    .foregroundStyle(.white).padding(18)
                    .background(Theme.workoutGradient, in: RoundedRectangle(cornerRadius: Theme.cardRadius))
                    ForEach(entries) { entry in
                        exerciseCard(entry)
                    }
                    Button(action: add) {
                        Label("Add Exercise", systemImage: "plus.circle.fill")
                            .font(.headline).frame(maxWidth: .infinity, minHeight: 44)
                    }
                    TextField("Workout notes", text: $workout.notes, axis: .vertical).card()
                }.padding()
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Workout overview")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func exerciseCard(_ entry: WorkoutExercise) -> some View {
        let sets = entry.orderedSets
        let history = entry.exercise.flatMap { histories[$0.key] }
        return VStack(spacing: 10) {
            Button { select(entry) } label: {
                HStack(spacing: 10) {
                    if let exercise = entry.exercise {
                        ExerciseIcon(exercise: exercise, size: 36)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(exercise.displayName).font(.headline).foregroundStyle(Color.primary)
                            if let letter = workout.supersetLetter(of: entry) {
                                Text("Superset \(letter)").font(.caption.weight(.medium)).foregroundStyle(Theme.accent)
                            }
                        }
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.subheadline.bold()).foregroundStyle(.secondary)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
            ForEach(Array(sets.enumerated()), id: \.element.persistentModelID) { index, set in
                HStack(spacing: 10) {
                    Text(SetSuggestions.label(for: index, in: sets))
                        .font(.caption.bold()).frame(width: 26, height: 26)
                        .background(Color.secondary.opacity(0.09), in: Circle())
                    Text(entry.setDescription(at: index, history: history, unit: unit) ?? "–")
                        .foregroundStyle(set.isCompleted ? Color.primary : Color.secondary)
                    Spacer(minLength: 0)
                    if let rir = set.rir { Text("RIR \(RIRTrack.label(rir))").font(.caption).foregroundStyle(.secondary) }
                    Image(systemName: set.isCompleted ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(set.isCompleted ? Color.green : Color.secondary.opacity(0.45))
                }.monospacedDigit().font(.subheadline.weight(.medium))
            }
        }.card()
    }
}
