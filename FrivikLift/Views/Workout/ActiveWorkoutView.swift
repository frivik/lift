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
    @State private var selectedID: PersistentIdentifier?
    @State private var showOverview = false
    @State private var openPickerAfterOverview = false
    @AppStorage("showRIR") private var showRIR = true
    @State private var showWorkoutInfo = false
    @State private var showPicker = false
    @State private var confirmFinish = false
    @State private var discardAfterInfo = false
    @State private var confirmDiscard = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var minimizedStart: Date?
    @State private var completedTick = 0
    @State private var plateTarget: PlateTarget?

    private struct PlateTarget: Identifiable {
        let id = UUID()
        let kg: Double
    }

    private var restTimer: RestTimer { appState.restTimer }

    private var expandedRest: Bool {
        restTimer.isRunning && minimizedStart != restTimer.startDate
    }

    private var motion: Animation? { reduceMotion ? nil : .snappy(duration: 0.38) }

    private func timerView(_ entries: [WorkoutExercise], compact: Bool) -> some View {
        RestTimerBar(timer: restTimer, next: nextPreview(entries), compact: compact, toggle: {
            withAnimation(motion) { minimizedStart = compact ? nil : restTimer.startDate }
        }, finish: { confirmFinish = true })
    }

    var body: some View {
        let entries = workout.orderedExercises
        NavigationStack {
            Group {
                if isEditing || entries.isEmpty {
                    List {
                        if isEditing {
                            TextField("Workout name", text: $workout.name)
                            Text(workout.startedAt, format: .dateTime.day().month().year())
                            ForEach(entries) { entry in
                                exerciseSection(entry, entries: entries)
                            }
                        }
                        addButton
                        TextField("Workout notes", text: $workout.notes, axis: .vertical)
                    }
                } else {
                    ZStack {
                        if expandedRest {
                            timerView(entries, compact: false)
                                .transition(reduceMotion ? .identity : .move(edge: .bottom).combined(with: .opacity))
                        } else {
                            pager(entries)
                                .transition(reduceMotion ? .identity : .opacity.combined(with: .scale(scale: 0.96)))
                        }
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
                if !isEditing {
                    ToolbarItem(placement: .principal) {
                        HStack(spacing: 8) {
                            Button { showWorkoutInfo = true } label: {
                                Label("Workout", systemImage: "info.circle")
                                    .labelStyle(.titleAndIcon)
                                    .font(.subheadline.weight(.medium))
                            }
                            .accessibilityLabel("Workout options")
                            WatchHeartRateLabel()
                        }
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
                if !isEditing && !entries.isEmpty {
                    VStack(spacing: 0) {
                        if restTimer.isRunning && !expandedRest {
                            timerView(entries, compact: true)
                        }
                        overviewHandle
                    }
                }
            }
            .animation(motion, value: expandedRest)
            .sheet(isPresented: $showOverview, onDismiss: {
                context.saveReportingErrors()
                if openPickerAfterOverview {
                    openPickerAfterOverview = false
                    showPicker = true
                }
            }) {
                WorkoutOverview(workout: workout, unit: unit, histories: histories, select: { entry in
                    selectedID = entry.persistentModelID
                    minimizedStart = restTimer.startDate
                    showOverview = false
                }, add: {
                    openPickerAfterOverview = true
                    showOverview = false
                })
            }
            .sheet(isPresented: $showWorkoutInfo, onDismiss: {
                context.saveReportingErrors()
                if discardAfterInfo { discardAfterInfo = false; confirmDiscard = true }
            }) { workoutInfo }
            .sheet(item: $plateTarget) { target in
                PlateCalculatorView(initialKg: target.kg)
            }
            .sheet(isPresented: $showPicker) {
                ExercisePickerView { selected in add(selected) }
            }
            .saveWarning()
            .confirmationDialog("Finish workout?", isPresented: $confirmFinish, titleVisibility: .visible) {
                Button("Finish Workout") { finish() }
                Button("Keep Training", role: .cancel) {}
            } message: {
                Text(finishMessage)
            }
            // An alert, not a confirmation dialog: opened from the info sheet's dismissal, the dialog
            // came up as a popover without its background, its text over the workout screen.
            .alert("Discard this workout?", isPresented: $confirmDiscard) {
                Button("Discard Workout", role: .destructive) { discard() }
                Button("Keep Training", role: .cancel) {}
            } message: {
                Text("All sets logged in this workout will be deleted.")
            }
            .sensoryFeedback(.impact(weight: .medium), trigger: completedTick)
            .sensoryFeedback(.success, trigger: restTimer.finishedCount)
            .onChange(of: workout.currentSet?.persistentModelID) { old, _ in
                // Follow completions from the watch too, without overriding a swipe to another page.
                if !isEditing, let old, entries.contains(where: { entry in
                    entry.persistentModelID == selectedID && entry.allSets.contains { $0.persistentModelID == old && $0.isCompleted }
                }) {
                    withAnimation(motion) { selectedID = workout.currentSet?.workoutExercise?.persistentModelID ?? selectedID }
                }
            }
            .onAppear(perform: refreshHistories)
            .onChange(of: WatchBridge.fingerprint(of: workout)) {
                if !isEditing { WatchBridge.shared.scheduleSync() }
            }
            .onChange(of: workout.allExercises.count) { refreshHistories() }
        }
    }

    // MARK: Sections

    private var addButton: some View {
        Button { showPicker = true } label: {
            Label("Add Exercise", systemImage: "plus.circle.fill")
        }
    }

    private func exerciseSection(_ entry: WorkoutExercise, entries: [WorkoutExercise]) -> some View {
        ExerciseLogSection(
            entry: entry,
            history: entry.exercise.flatMap { histories[$0.key] },
            unit: unit,
            canMoveUp: entry != entries.first,
            canMoveDown: entry != entries.last,
            currentSetID: isEditing ? nil : entry.nextOpenSet?.persistentModelID,
            isEditing: isEditing,
            onSetCompleted: setCompleted,
            onMove: { offset in
                selectedID = entry.persistentModelID
                WorkoutBuilder.move(entry, in: workout, by: offset)
            },
            onRemove: {
                WorkoutBuilder.remove(entry, from: workout, context: context)
                selectedID = workout.currentSet?.workoutExercise?.persistentModelID
            },
            onShowPlates: { plateTarget = PlateTarget(kg: $0) }
        )
    }

    private func visibleEntry(_ entries: [WorkoutExercise]) -> WorkoutExercise? {
        entries.first { $0.persistentModelID == selectedID } ?? workout.currentSet?.workoutExercise ?? entries.first
    }

    private func pager(_ entries: [WorkoutExercise]) -> some View {
        let visible = visibleEntry(entries)
        let index = entries.firstIndex { $0 == visible } ?? 0
        let sets = entries.flatMap(\.allSets)
        let done = sets.filter(\.isCompleted).count
        let selection = Binding(get: { visibleEntry(entries)?.persistentModelID }, set: { selectedID = $0 })
        return VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button { withAnimation(motion) { selectedID = entries[index-1].persistentModelID } } label: {
                    Image(systemName: "chevron.left").frame(width: 32, height: 44)
                }.disabled(index == 0).accessibilityLabel("Previous exercise")
                VStack(spacing: 6) {
                    HStack {
                        Text("Exercise \(index + 1) of \(entries.count)")
                        Spacer()
                        HStack(spacing: 4) { Text("\(done)/\(sets.count)"); Text("Sets") }
                    }.font(.caption.weight(.semibold)).foregroundStyle(.secondary).monospacedDigit()
                    ProgressView(value: Double(done), total: Double(max(1, sets.count)))
                        .animation(motion, value: done)
                }
                Button { withAnimation(motion) { selectedID = entries[index+1].persistentModelID } } label: {
                    Image(systemName: "chevron.right").frame(width: 32, height: 44)
                }.disabled(index >= entries.count - 1).accessibilityLabel("Next exercise")
            }.padding(.horizontal, 12)
            TabView(selection: selection) {
                ForEach(entries) { entry in
                    List {
                        exerciseSection(entry, entries: entries)
                    }
                    .modifier(WorkoutEntrance(trigger: selectedID == entry.persistentModelID, horizontal: true))
                    .contentMargins(.top, 8, for: .scrollContent)
                    .listStyle(.insetGrouped)
                    .tag(Optional(entry.persistentModelID))
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .onAppear { selectedID = visible?.persistentModelID }
    }

    private var overviewHandle: some View {
        Button { showOverview = true } label: {
            VStack(spacing: 6) {
                Capsule().fill(.secondary.opacity(0.45)).frame(width: 38, height: 4)
                Label("Workout overview", systemImage: "list.bullet")
                    .font(.subheadline.weight(.semibold))
            }
            .frame(maxWidth: .infinity, minHeight: 50)
            .contentShape(Rectangle())
        }
        .simultaneousGesture(DragGesture(minimumDistance: 12).onEnded {
            if $0.translation.height < -20 { showOverview = true }
        })
        .background(.bar)
    }

    private func nextPreview(_ entries: [WorkoutExercise]) -> String? {
        guard let set = visibleEntry(entries)?.nextOpenSet ?? workout.currentSet,
              let entry = set.workoutExercise, let exercise = entry.exercise,
              let index = entry.orderedSets.firstIndex(of: set) else { return nil }
        let target = entry.setDescription(at: index, history: histories[exercise.key], unit: unit)
        return target.map { exercise.displayName + "\n" + $0 } ?? exercise.displayName
    }

    private var workoutInfo: some View {
        NavigationStack {
            Form {
                TextField("Workout name", text: $workout.name)
                Toggle("Show RIR", isOn: $showRIR)
                RestPreferences()
                LabeledContent("Duration") {
                    Text(workout.startedAt, style: .timer).monospacedDigit()
                }
                LabeledContent("Working sets", value: "\(workout.completedWorkingSets.count)")
                LabeledContent("Volume", value: Fmt.weight(workout.volumeKg, unit))
                Button(role: .destructive) { showWorkoutInfo = false; discardAfterInfo = true } label: {
                    Label("Discard Workout", systemImage: "trash")
                }
            }
            .navigationTitle("Workout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                Button("Done") { showWorkoutInfo = false }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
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
        withAnimation(motion) { completedTick += 1 }
        context.saveReportingErrors()
        guard !isEditing else { return }
        appState.setCompleted(item)
        if let entry = item.workoutExercise {
            let next = workout.nextExercise(after: entry)
            withAnimation(motion) { selectedID = (next ?? entry).persistentModelID }
        }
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
        var firstAdded: WorkoutExercise?
        for exercise in exercises {
            let history = histories[exercise.key] ?? ExerciseHistoryContext.build(for: exercise, before: cutoff, settings: settings)
            histories[exercise.key] = history
            let added = WorkoutBuilder.addExercise(exercise, to: workout, setCount: history.recommendation.targetSets, context: context)
            if firstAdded == nil { firstAdded = added }
        }
        context.saveReportingErrors()
        minimizedStart = restTimer.startDate
        selectedID = firstAdded?.persistentModelID
    }

    private func finish() {
        guard isEditing else {
            appState.finish(workout, context: context)
            return
        }
        WorkoutBuilder.cleanUp(workout, autoComplete: true, context: context)
        if workout.endedAt == nil {
            workout.endedAt = .now
        }
        guard context.saveReportingErrors() else { return }
        dismiss()
    }

    private func discard() {
        appState.discard(workout, context: context)
        dismiss()
    }
}

/// Animate the actual new content even when SwiftUI reuses a list cell.
struct WorkoutEntrance<Value: Equatable>: ViewModifier {
    let trigger: Value
    let horizontal: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visible = false

    func body(content: Content) -> some View {
        content
            .opacity(visible || reduceMotion || horizontal ? 1 : 0.6)
            .offset(x: visible || reduceMotion || !horizontal ? 0 : 24,
                    y: visible || reduceMotion || horizontal ? 0 : 22)
            .task(id: trigger) {
                guard !reduceMotion else { visible = true; return }
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) { visible = false }
                do { try await Task.sleep(for: .milliseconds(16)) } catch { return }
                withAnimation(.smooth(duration: 0.32)) { visible = true }
            }
    }
}
