import SwiftUI
import SwiftData

/// One exercise inside the workout logger: recommendation, set table, add set, notes.
struct ExerciseLogSection: View {
    @Bindable var entry: WorkoutExercise
    let history: ExerciseHistoryContext?
    let unit: WeightUnit
    let canMoveUp: Bool
    let canMoveDown: Bool
    /// The set to do now (shown large, with buttons to tap); nil when editing or all done.
    var currentSetID: PersistentIdentifier? = nil
    let isEditing: Bool
    let onSetCompleted: (SetEntry) -> Void
    let onMove: (Int) -> Void
    let onRemove: () -> Void
    /// Opens the plate calculator (presented by the workout screen, not from inside the list).
    var onShowPlates: (Double) -> Void = { _ in }

    @Environment(\.modelContext) private var context
    @State private var expanded = false
    @Environment(AppState.self) private var appState
    @State private var showRestSettings = false
    @State private var showReason = false
    @State private var showNote = false

    private var loadType: LoadType { entry.exercise?.loadType ?? .weight }
    private var usesBar: Bool {
        guard let equipment = entry.exercise?.equipment else { return false }
        return [.barbell, .trapBar, .ezBar, .smith].contains(equipment)
    }

    var body: some View {
        let sets = entry.orderedSets
        let currentIndex = sets.firstIndex { $0.persistentModelID == currentSetID }
        let current = currentIndex.map { sets[$0] }
        let showTable = isEditing || expanded || current == nil
        Section {
            header(current: current, sets: sets)
                .id(entry.persistentModelID)
                .listRowSeparator(.hidden)

            if let index = currentIndex, let current {
                if !current.isWarmup, let recommendation = history?.recommendation {
                    recommendationRow(recommendation, compact: true)
                        .listRowInsets(EdgeInsets(top: 0, leading: 18, bottom: 0, trailing: 18))
                        .listRowSeparator(.hidden)
                }
                CurrentSetPanel(
                    item: current,
                    previous: previousText(for: index, in: sets),
                    placeholder: suggestion(for: index, in: sets),
                    unit: unit,
                    loadType: loadType,
                    step: weightStep,
                    repRange: entry.exercise?.repRange ?? 8...12,
                    onComplete: { complete(current, at: index, in: sets) }
                )
                .id(current.persistentModelID)
                .modifier(WorkoutEntrance(trigger: current.persistentModelID, horizontal: false))
                Button {
                    withAnimation(.snappy) { expanded.toggle() }
                } label: {
                    HStack {
                        Label("Sets", systemImage: "list.bullet")
                        Spacer()
                        ForEach(sets.count <= 8 ? sets : []) { set in
                            Image(systemName: set.isCompleted ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(set.isCompleted ? Color.green : Color.secondary)
                                .accessibilityHidden(true)
                        }
                        Image(systemName: expanded ? "chevron.up" : "chevron.down")
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Color.secondary)
                }
                .buttonStyle(.borderless)
                .accessibilityValue("\(sets.filter(\.isCompleted).count)/\(sets.count)")
            } else if isEditing, let recommendation = history?.recommendation {
                recommendationRow(recommendation)
            }
            if showTable {
                setTable(sets)
            }
            exerciseActions
        }
        .sheet(isPresented: $showRestSettings) {
            if let exercise = entry.exercise {
                NavigationStack {
                    Form { ExerciseRestControl(exercise: exercise) }
                        .navigationTitle(exercise.displayName)
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar { Button("Done") { showRestSettings = false } }
                }.presentationDetents([.medium, .large])
            }
        }
        .onChange(of: currentSetID) { _, _ in
            expanded = false
            showReason = false
        }
    }

    @ViewBuilder
    private func setTable(_ sets: [SetEntry]) -> some View {
        let prIndex = personalRecordIndex(in: sets)
        columnHeader
        ForEach(Array(sets.enumerated()), id: \.element.persistentModelID) { index, item in
            let isCurrent = item.persistentModelID == currentSetID
            SetRow(
                item: item,
                label: label(for: index, in: sets),
                previous: previousText(for: index, in: sets),
                placeholder: suggestion(for: index, in: sets),
                unit: unit,
                loadType: loadType,
                isPR: index == prIndex,
                onToggleWarmup: { item.isWarmup.toggle() },
                onComplete: { complete(item, at: index, in: sets) }
            )
            .listRowBackground(rowBackground(completed: item.isCompleted, current: isCurrent))
        }
        .onDelete { offsets in
            let doomed = offsets.compactMap { sets[safe: $0] }
            withAnimation { WorkoutBuilder.delete(doomed, from: entry, context: context) }
        }
    }

    @ViewBuilder
    private var exerciseActions: some View {
        HStack {
            Button {
                withAnimation { _ = WorkoutBuilder.addSet(to: entry, context: context) }
            } label: {
                Label("Add Set", systemImage: "plus")
                    .font(.subheadline.weight(.semibold))
            }
            .buttonStyle(.borderless)
            Spacer()
            if !showNote && entry.notes.isEmpty {
                Button {
                    withAnimation { showNote = true }
                } label: {
                    Label("Note", systemImage: "note.text.badge.plus")
                        .font(.subheadline)
                }
                .buttonStyle(.borderless)
            }
        }
        if showNote || !entry.notes.isEmpty {
            TextField(notePlaceholder, text: $entry.notes, axis: .vertical)
                .font(.subheadline)
                .lineLimit(1...4)
        } else if let lastNote = history?.lastNote {
            Label("Last time: \(lastNote)", systemImage: "note.text")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
    }

    private func rowBackground(completed: Bool, current: Bool) -> some View {
        let base = Color(uiColor: .secondarySystemGroupedBackground)
        return ZStack {
            base
            if completed {
                Color.green.opacity(0.14)
            } else if current {
                Theme.accent.opacity(0.07)
            }
        }
    }

    private var weightStep: Double {
        let settings = TrainingSettings.current
        return entry.exercise.map { settings.step(for: $0) } ?? settings.increment
    }

    private var notePlaceholder: String {
        if let lastNote = history?.lastNote { return String(localized: "Last time: \(lastNote)") }
        return String(localized: "Note for this exercise (seat height, grip, how it felt…)")
    }

    // MARK: Pieces

    private func header(current: SetEntry?, sets: [SetEntry]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if let superset = supersetInfo {
                HStack(spacing: 6) {
                    Text("Superset \(superset.letter)")
                        .font(.caption2.weight(.bold))
                        .textCase(.uppercase)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Theme.accent.opacity(0.15), in: Capsule())
                        .foregroundStyle(Theme.accent)
                    Text(superset.detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .textCase(nil)
            }
            HStack(spacing: 12) {
                if let exercise = entry.exercise {
                    ExerciseIcon(exercise: exercise, size: 40)
                }
                if let current {
                    CurrentExerciseBar(entry: entry, current: current)
                    Spacer(minLength: 0)
                } else {
                    Text(entry.exercise?.displayName ?? String(localized: "Exercise")).font(.headline)
                    Spacer()
                    if !isEditing && !sets.isEmpty {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    }
                }
                optionsMenu
            }
        }
        .textCase(nil)
        .padding(.vertical, 4)
    }

    private var optionsMenu: some View {
        Menu {
            if entry.exercise != nil {
                Button { showRestSettings = true } label: {
                    Label("Rest timer", systemImage: "timer")
                }
            }
            if loadType == .weight {
                Button {
                    addWarmups()
                } label: {
                    Label("Add Warm-up Sets", systemImage: "flame")
                }
                .disabled(workingWeightKg(in: entry.orderedSets) == nil)
            }
            if usesBar {
                Button { onShowPlates(workingWeightKg(in: entry.orderedSets) ?? 0) } label: { Label("Plate Calculator", systemImage: "circle.circle") }
            }
            Divider()
            if let workout = entry.workout {
                if canMoveDown {
                    Button {
                        withAnimation { WorkoutBuilder.supersetWithNext(entry, in: workout) }
                    } label: {
                        Label("Superset with Next", systemImage: "link")
                    }
                }
                if entry.supersetGroup != nil {
                    Button {
                        withAnimation { WorkoutBuilder.removeFromSuperset(entry, in: workout) }
                    } label: {
                        Label("Remove from Superset", systemImage: "link.badge.plus")
                    }
                }
            }
            Button { onMove(-1) } label: { Label("Move Up", systemImage: "arrow.up") }
                .disabled(!canMoveUp)
            Button { onMove(1) } label: { Label("Move Down", systemImage: "arrow.down") }
                .disabled(!canMoveDown)
            Divider()
            Button(role: .destructive, action: onRemove) {
                Label("Remove Exercise", systemImage: "trash")
            }
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(.title3)
        }
        .accessibilityLabel("Exercise options")
    }

    private struct SupersetInfo {
        let letter: String
        let detail: String
    }

    private var supersetInfo: SupersetInfo? {
        guard let group = entry.supersetGroup, let workout = entry.workout else { return nil }
        let ordered = workout.orderedExercises
        let members = ordered.filter { $0.supersetGroup == group }
        guard members.count > 1 else { return nil }
        var groups: [Int] = []
        for item in ordered {
            if let value = item.supersetGroup, !groups.contains(value) { groups.append(value) }
        }
        let index = groups.firstIndex(of: group) ?? 0
        let letter = String(UnicodeScalar(UInt8(65 + index % 26)))
        let others = members.filter { $0.persistentModelID != entry.persistentModelID }.compactMap { $0.exercise?.displayName }
        let isLast = members.last?.persistentModelID == entry.persistentModelID
        let names = others.formatted(.list(type: .and))
        let detail = isLast
            ? String(localized: "with \(names) · rest after this", comment: "Superset info on the last exercise of a superset")
            : String(localized: "with \(names) · no rest, go straight on", comment: "Superset info on an exercise followed by another in the same superset")
        return SupersetInfo(letter: letter, detail: detail)
    }

    private func recommendationRow(_ recommendation: Recommendation, compact: Bool = false) -> some View {
        Button {
            withAnimation(.snappy) { showReason.toggle() }
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 10) {
                    Image(systemName: recommendation.symbol)
                        .font(.title3)
                        .foregroundStyle(recommendation.tint)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(recommendation.headline)
                            .font(.subheadline.weight(.semibold))
                        if !compact || showReason {
                            Text(recommendation.summary(unit: unit))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                    Spacer()
                    Image(systemName: showReason ? "chevron.up" : "info.circle")
                        .foregroundStyle(.secondary)
                }
                if showReason {
                    Text(recommendation.reason)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if loadType != .weight {
                        Text(loadType.entryHint)
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var columnHeader: some View {
        HStack(spacing: 8) {
            Text("Set").frame(width: 30)
            Text("Previous").frame(maxWidth: .infinity, alignment: .leading)
            Text(loadType.columnTitle(unit)).frame(width: 64)
            Text("Reps").frame(width: 48)
            Text("RIR").frame(width: 40)
            Image(systemName: "checkmark").frame(width: 32)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(.secondary)
        .accessibilityHidden(true)
    }

    // MARK: Logic

    private func label(for index: Int, in sets: [SetEntry]) -> String {
        SetSuggestions.label(for: index, in: sets)
    }

    private func previousText(for index: Int, in sets: [SetEntry]) -> String {
        SetSuggestions.previousText(for: index, in: sets, history: history, unit: unit) ?? "–"
    }

    private func suggestion(for index: Int, in sets: [SetEntry]) -> SetSuggestion {
        SetSuggestions.suggestion(for: index, in: sets, history: history, loadType: loadType)
    }

    private func workingWeightKg(in sets: [SetEntry]) -> Double? {
        SetSuggestions.workingWeightKg(in: sets, history: history, loadType: loadType)
    }

    private func addWarmups() {
        guard let working = workingWeightKg(in: entry.orderedSets) else { return }
        withAnimation {
            _ = WorkoutBuilder.addWarmups(to: entry, workingKg: working, settings: TrainingSettings.current, context: context)
        }
        context.saveReportingErrors()
    }

    private func complete(_ item: SetEntry, at index: Int, in sets: [SetEntry]) {
        if item.isCompleted {
            if appState.restTimer.setID == WatchBridge.id(of: item) { appState.restTimer.stop() }
            item.isCompleted = false
            item.completedAt = nil
            return
        }
        let suggestion = suggestion(for: index, in: sets)
        if !item.hasEnteredWeight, let weight = suggestion.weightKg, weight > 0 {
            item.weightKg = weight
        }
        if item.reps <= 0, let reps = suggestion.reps {
            item.reps = reps
        }
        guard item.reps > 0 else { return }
        WorkoutBuilder.markCompleted(item)
        onSetCompleted(item)
    }

    /// Index of the best completed set if it beats every previous session.
    private func personalRecordIndex(in sets: [SetEntry]) -> Int? {
        guard let history else { return nil }
        var bestIndex: Int?
        var bestValue = 0.0
        var bestRepsIndex: Int?
        var bestReps = 0
        for (index, item) in sets.enumerated() where item.isCompleted && !item.isWarmup {
            let e1RM = item.estimatedOneRepMax
            if e1RM > 0 {
                if e1RM > bestValue {
                    bestValue = e1RM
                    bestIndex = index
                }
            } else if item.reps > bestReps {
                bestReps = item.reps
                bestRepsIndex = index
            }
        }
        if let bestIndex, history.bestE1RM > 0, bestValue > history.bestE1RM + 0.01 {
            return bestIndex
        }
        if let bestRepsIndex, history.bestE1RM == 0, history.bestUnloadedReps > 0, bestReps > history.bestUnloadedReps {
            return bestRepsIndex
        }
        return nil
    }
}
