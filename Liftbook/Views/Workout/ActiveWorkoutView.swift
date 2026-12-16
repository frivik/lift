import SwiftUI
import SwiftData

/// Logs a workout in progress, or edits a finished one (`isEditing`).
struct ActiveWorkoutView: View {
    @Bindable var workout: Workout
    var isEditing = false

    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @AppStorage(SettingsKey.unit) private var unit: WeightUnit = .localeDefault

    @State private var histories: [String: ExerciseHistoryContext] = [:]
    @State private var showPicker = false
    @State private var confirmFinish = false
    @State private var confirmDiscard = false
    @State private var completedTick = 0
    @State private var plateTarget: PlateTarget?

    private struct PlateTarget: Identifiable {
        let id = UUID()
        let kg: Double
    }

    private var restTimer: RestTimer { appState.restTimer }

    var body: some View {
        let entries = workout.orderedExercises
        let currentSet = isEditing ? nil : workout.currentSet
        let currentSetID = currentSet?.persistentModelID
        NavigationStack {
            ScrollViewReader { proxy in
            List {
                summarySection

                ForEach(Array(entries.enumerated()), id: \.element.persistentModelID) { index, entry in
                    ExerciseLogSection(
                        entry: entry,
                        history: entry.exercise.flatMap { histories[$0.key] },
                        unit: unit,
                        canMoveUp: index > 0,
                        canMoveDown: index < entries.count - 1,
                        currentSetID: currentSetID,
                        onSetCompleted: setCompleted,
                        onMove: { offset in
                            withAnimation { WorkoutBuilder.move(entry, in: workout, by: offset) }
                        },
                        onRemove: {
                            withAnimation { WorkoutBuilder.remove(entry, from: workout, context: context) }
                        },
                        onShowPlates: { kg in plateTarget = PlateTarget(kg: kg) }
                    )
                }

                Section {
                    Button {
                        showPicker = true
                    } label: {
                        Label("Add Exercise", systemImage: "plus.circle.fill")
                            .font(.headline)
                    }
                    TextField("Workout notes", text: $workout.notes, axis: .vertical)
                        .lineLimit(1...5)
                }

                if !isEditing {
                    Section {
                        Button(role: .destructive) {
                            confirmDiscard = true
                        } label: {
                            Label("Discard Workout", systemImage: "trash")
                                .frame(maxWidth: .infinity)
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .onChange(of: currentSetID) { old, new in
                // A set was checked off: bring the next one to the top, so its panel sits
                // fully in view above the rest timer instead of sliding under the bars.
                guard old != nil, let new else { return }
                Task { @MainActor in
                    // Let the panel move to its new row first.
                    try? await Task.sleep(for: .milliseconds(150))
                    withAnimation(.snappy) { proxy.scrollTo(new, anchor: .top) }
                }
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                // The exercise being worked on stays in view while its sets scroll past.
                if let currentSet, let entry = currentSet.workoutExercise {
                    CurrentExerciseBar(
                        entry: entry,
                        current: currentSet,
                        recommendation: entry.exercise.flatMap { histories[$0.key] }?.recommendation,
                        unit: unit
                    ) {
                        withAnimation(.snappy) { proxy.scrollTo(currentSet.persistentModelID, anchor: .top) }
                    }
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(isEditing ? Text("Edit Workout") : Text("Workout"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if !isEditing {
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "chevron.down")
                        }
                        .accessibilityLabel("Minimize workout")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(isEditing ? LocalizedStringKey("Done") : LocalizedStringKey("Finish")) {
                        dismissKeyboard()
                        if isEditing {
                            finish()
                        } else {
                            confirmFinish = true
                        }
                    }
                    .fontWeight(.semibold)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { dismissKeyboard() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if !isEditing && restTimer.isRunning {
                    RestTimerBar(timer: restTimer)
                }
            }
            .animation(.snappy, value: restTimer.isRunning)
            .animation(.snappy, value: currentSetID)
            .sheet(item: $plateTarget) { target in
                PlateCalculatorView(initialKg: target.kg)
            }
            .sheet(isPresented: $showPicker) {
                ExercisePickerView { selected in add(selected) }
            }
            .confirmationDialog("Finish workout?", isPresented: $confirmFinish, titleVisibility: .visible) {
                Button("Finish Workout") { finish() }
                Button("Keep Training", role: .cancel) {}
            } message: {
                Text(finishMessage)
            }
            .confirmationDialog("Discard this workout?", isPresented: $confirmDiscard, titleVisibility: .visible) {
                Button("Discard Workout", role: .destructive) { discard() }
            } message: {
                Text("All sets logged in this workout will be deleted.")
            }
            .sensoryFeedback(.impact(weight: .medium), trigger: completedTick)
            .sensoryFeedback(.success, trigger: restTimer.finishedCount)
            .onAppear(perform: refreshHistories)
            .onChange(of: WatchBridge.fingerprint(of: workout)) {
                if !isEditing { WatchBridge.shared.scheduleSync() }
            }
            .onChange(of: workout.allExercises.count) { refreshHistories() }
        }
    }

    // MARK: Sections

    private var summarySection: some View {
        Section {
            TextField("Workout name", text: $workout.name)
                .font(.title3.weight(.bold))
            HStack(spacing: 16) {
                if isEditing {
                    Label {
                        Text(workout.startedAt, format: .dateTime.day().month().year())
                    } icon: {
                        Image(systemName: "calendar")
                    }
                } else {
                    Label {
                        Text(workout.startedAt, style: .timer)
                            .monospacedDigit()
                    } icon: {
                        Image(systemName: "stopwatch")
                    }
                }
                Label(Fmt.sets(workout.completedWorkingSets.count), systemImage: "checkmark.circle")
                Label(Fmt.compactWeight(workout.volumeKg, unit), systemImage: "scalemass")
                if !isEditing {
                    WatchHeartRateLabel()
                }
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        }
    }

    private var finishMessage: String {
        let allSets = workout.allExercises.flatMap(\.allSets)
        let done = allSets.filter(\.isCompleted).count
        let open = allSets.count - done
        if done == 0 {
            return String(localized: "No sets are checked off yet, so this workout will be discarded.")
        }
        let logged = String(localized: "\(done) sets logged.")
        guard open > 0 else { return logged }
        return logged + " " + String(localized: "\(open) unchecked sets will be removed.")
    }

    // MARK: Actions

    private func setCompleted(_ item: SetEntry) {
        completedTick += 1
        try? context.save()
        guard !isEditing else { return }
        appState.setCompleted(item)
    }

    private func refreshHistories() {
        let settings = TrainingSettings.current
        let cutoff: Date? = isEditing ? workout.startedAt : nil
        for entry in workout.allExercises {
            guard let exercise = entry.exercise, histories[exercise.key] == nil else { continue }
            histories[exercise.key] = ExerciseHistoryContext.build(for: exercise, before: cutoff, settings: settings)
        }
    }

    private func add(_ exercises: [Exercise]) {
        let settings = TrainingSettings.current
        let cutoff: Date? = isEditing ? workout.startedAt : nil
        for exercise in exercises {
            let history = histories[exercise.key] ?? ExerciseHistoryContext.build(for: exercise, before: cutoff, settings: settings)
            histories[exercise.key] = history
            WorkoutBuilder.addExercise(exercise, to: workout, setCount: history.recommendation.targetSets, context: context)
        }
        try? context.save()
    }

    private func finish() {
        guard isEditing else {
            appState.finish(workout, context: context)
            dismiss()
            return
        }
        WorkoutBuilder.cleanUp(workout, autoComplete: true, context: context)
        if workout.endedAt == nil {
            workout.endedAt = .now
        }
        try? context.save()
        dismiss()
    }

    private func discard() {
        appState.discard(workout, context: context)
        dismiss()
    }
}
