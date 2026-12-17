import SwiftUI
import SwiftData

struct WorkoutDetailView: View {
    @Bindable var workout: Workout

    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.unit) private var unit: WeightUnit = .localeDefault

    @State private var editing = false
    @State private var confirmDelete = false
    @State private var namingRoutine = false
    @State private var routineName = ""
    @State private var savedRoutine = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(workout.startedAt, format: .dateTime.weekday(.wide).day().month(.wide).year().hour().minute())
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                HStack(spacing: 12) {
                    StatTile(title: "Duration", value: Fmt.duration(workout.duration), symbol: "stopwatch")
                    StatTile(title: "Sets", value: "\(workout.completedWorkingSets.count)", symbol: "checkmark.circle.fill", tint: .green)
                    StatTile(title: "Volume", value: Fmt.compactWeight(workout.volumeKg, unit), symbol: "scalemass.fill", tint: .blue)
                }

                ForEach(workout.orderedExercises) { entry in
                    exerciseCard(entry)
                }

                if !workout.notes.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Notes").font(.headline)
                        Text(workout.notes).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card()
                }
            }
            .padding()
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle(workout.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button { editing = true } label: { Label("Edit Workout", systemImage: "pencil") }
                    Button { appState.startWorkout(from: workout, context: context) } label: {
                        Label("Repeat Workout", systemImage: "arrow.clockwise")
                    }
                    Button {
                        routineName = workout.name
                        namingRoutine = true
                    } label: {
                        Label("Save as Routine", systemImage: "list.bullet.rectangle")
                    }
                    Divider()
                    Button(role: .destructive) { confirmDelete = true } label: {
                        Label("Delete Workout", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .accessibilityLabel("Workout options")
            }
        }
        .fullScreenCover(isPresented: $editing) {
            ActiveWorkoutView(workout: workout, isEditing: true)
        }
        .alert("Save as Routine", isPresented: $namingRoutine) {
            TextField("Routine name", text: $routineName)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                let name = routineName.trimmingCharacters(in: .whitespacesAndNewlines)
                WorkoutBuilder.makeRoutine(from: workout, name: name.isEmpty ? workout.name : name, context: context)
                savedRoutine = true
            }
        } message: {
            Text("Saves these exercises, set counts and supersets so you can start them from the Train tab.")
        }
        .alert("Routine saved", isPresented: $savedRoutine) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Find it under Routines on the Train tab.")
        }
        .confirmationDialog("Delete this workout?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete Workout", role: .destructive) {
                let doomed = workout
                let modelContext = context
                dismiss()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    modelContext.delete(doomed)
                    modelContext.saveReportingErrors()
                }
            }
        } message: {
            Text("This permanently deletes the workout and all its sets.")
        }
    }

    private func exerciseCard(_ entry: WorkoutExercise) -> some View {
        let sets = entry.orderedSets
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                if let exercise = entry.exercise {
                    ExerciseIcon(exercise: exercise, size: 36)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.exercise?.displayName ?? String(localized: "Exercise")).font(.headline)
                    if let exercise = entry.exercise {
                        Text(exercise.subtitle).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
                if let letter = supersetLetter(for: entry) {
                    Text("Superset \(letter)")
                        .font(.caption2.weight(.bold))
                        .textCase(.uppercase)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Theme.accent.opacity(0.15), in: Capsule())
                        .foregroundStyle(Theme.accent)
                }
            }
            ForEach(Array(sets.enumerated()), id: \.element.persistentModelID) { index, item in
                HStack {
                    Text(verbatim: item.isWarmup ? Fmt.warmupLetter : "\(sets[..<index].filter { !$0.isWarmup }.count + 1)")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(item.isWarmup ? Color.orange : Color.secondary)
                        .frame(width: 24)
                    Text(Fmt.set(SetSnapshot(item), unit))
                        .monospacedDigit()
                    if let rir = item.rir {
                        Text("RIR \(rir >= 5 ? "5+" : "\(rir)")")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if item.estimatedOneRepMax > 0 && !item.isWarmup {
                        Text("e1RM \(Fmt.estimate(item.estimatedOneRepMax, unit))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
            }
            if !entry.notes.isEmpty {
                Label(entry.notes, systemImage: "note.text")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func supersetLetter(for entry: WorkoutExercise) -> String? {
        guard let group = entry.supersetGroup else { return nil }
        var groups: [Int] = []
        for item in workout.orderedExercises {
            if let value = item.supersetGroup, !groups.contains(value) { groups.append(value) }
        }
        guard workout.allExercises.filter({ $0.supersetGroup == group }).count > 1,
              let index = groups.firstIndex(of: group) else { return nil }
        return String(UnicodeScalar(UInt8(65 + index % 26)))
    }
}
