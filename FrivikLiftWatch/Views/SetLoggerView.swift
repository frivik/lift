import SwiftUI
import WatchKit

/// Log one set: turn the Digital Crown to change the weight or reps, tap Done
/// (or double-tap finger and thumb on Apple Watch Series 9, Ultra 2 and later).
struct SetLoggerView: View {
    let exercise: WatchExercise
    let set: WatchSet

    @Environment(WatchStore.self) private var store
    @State private var weight = 0.0
    @State private var reps = 0.0
    @FocusState private var focus: Field?
    @State private var picking: Field?
    @State private var lastPicked: Field?

    private enum Field: Identifiable {
        case weight, reps
        var id: Self { self }
    }

    private var step: Double { WatchFormat.step(exercise, pounds: store.isPounds) }

    var body: some View {
        VStack(spacing: 6) {
            Text(setTitle)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(set.isWarmup ? Color.orange : WatchTheme.accent)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(exercise.name)
                .font(.headline)
                .lineLimit(2)
                .minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 6) {
                valueBox(
                    value: WatchFormat.number(weight),
                    caption: weightCaption,
                    field: .weight
                )
                .digitalCrownRotation($weight, from: 0, through: 1_000, by: step, sensitivity: .medium, isContinuous: false, isHapticFeedbackEnabled: true)

                valueBox(
                    value: "\(Int(reps))",
                    caption: String(localized: "reps"),
                    field: .reps
                )
                .digitalCrownRotation($reps, from: 1, through: 100, by: 1, sensitivity: .low, isContinuous: false, isHapticFeedbackEnabled: true)
            }

            doneButton

            if let previous = set.previous {
                Text("Last time: \(previous)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .padding(.horizontal, 2)
        .onAppear(perform: load)
        .sheet(item: $picking, onDismiss: restoreFocus) { field in
            switch field {
            case .reps:
                ValueGridPicker(
                    title: String(localized: "Reps"),
                    values: Array(1...max(30, Int(reps) + 5)).map(Double.init),
                    selection: reps,
                    format: { "\(Int($0))" }
                ) { reps = $0 }
            case .weight:
                ValueGridPicker(
                    title: weightCaption,
                    values: weightChoices,
                    selection: weight,
                    format: WatchFormat.number
                ) { weight = $0 }
            }
        }
    }

    /// watchOS moves focus to the first field once a sheet closes; put it back on the one
    /// just picked, so the Digital Crown keeps adjusting that value.
    private func restoreFocus() {
        let field = lastPicked
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(350))
            focus = field
        }
    }

    /// Twelve steps either side of the current weight.
    private var weightChoices: [Double] {
        let center = (weight / step).rounded()
        let low = max(0, center - 12)
        return stride(from: low, through: center + 12, by: 1).map { $0 * step }
    }

    @ViewBuilder
    private var doneButton: some View {
        let button = Button(action: complete) {
            Label("Done", systemImage: "checkmark")
                .font(.headline)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .tint(.green)
        .disabled(reps < 1)
        if #available(watchOS 11.0, *) {
            button.handGestureShortcut(.primaryAction)
        } else {
            button
        }
    }

    private var setTitle: String {
        let working = exercise.sets.filter { !$0.isWarmup }
        var title: String
        if set.isWarmup {
            title = String(localized: "Warm-up")
        } else {
            let number = (working.firstIndex(where: { $0.id == set.id }) ?? 0) + 1
            title = String(localized: "Set \(number) of \(working.count)")
        }
        if let letter = exercise.supersetLetter {
            title = String(localized: "Superset \(letter)") + " · " + title
        }
        return title
    }

    private var weightCaption: String {
        // "kg", "+kg" (added weight) or "−kg" (assistance), in the user's unit.
        exercise.loadLabel
    }

    private func valueBox(value: String, caption: String, field: Field) -> some View {
        let isFocused = focus == field
        return VStack(spacing: 0) {
            Text(value)
                .font(.system(.title2, design: .rounded).weight(.semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(caption)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(Color.white.opacity(isFocused ? 0.16 : 0.08), in: RoundedRectangle(cornerRadius: 10))
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(isFocused ? WatchTheme.accent : .clear, lineWidth: 2)
        }
        .focusable(true)
        .focused($focus, equals: field)
        .onTapGesture {
            // The Digital Crown changes the focused value; a tap opens all values to pick from.
            focus = field
            lastPicked = field
            picking = field
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private func load() {
        let display = WatchFormat.display(set.weightKg, pounds: store.isPounds)
        weight = max(0, (display / step).rounded() * step)
        reps = Double(max(set.reps, 1))
        focus = .reps
    }

    private func complete() {
        let kg = WatchFormat.kg(fromDisplay: weight, pounds: store.isPounds)
        store.completeSet(set, weightKg: kg, reps: Int(reps.rounded()))
    }
}

/// Counting down the rest. Shows what's next and asks how many reps were left in the tank.
struct RestView: View {
    let workout: WatchWorkout
    let start: Date
    let end: Date

    @Environment(WatchStore.self) private var store

    var body: some View {
        ScrollView {
            VStack(spacing: 6) {
                Text("Rest")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(WatchTheme.accent)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(timerInterval: start...end, countsDown: true)
                    .font(.system(size: 46, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .frame(maxWidth: .infinity)
                ProgressView(timerInterval: start...end, countsDown: true) {
                    EmptyView()
                } currentValueLabel: {
                    EmptyView()
                }
                .tint(WatchTheme.accent)

                if let position = store.currentPosition(in: workout) {
                    let exercise = workout.exercises[position.exerciseIndex]
                    let set = exercise.sets[position.setIndex]
                    VStack(spacing: 1) {
                        Text("Next: \(exercise.name)")
                            .font(.footnote.weight(.semibold))
                            .lineLimit(2)
                            .multilineTextAlignment(.center)
                        Text(WatchFormat.set(set, in: exercise, unit: store.unitSymbol, pounds: store.isPounds))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                }

                HStack(spacing: 4) {
                    Button { store.adjustRest(by: -15) } label: { Text(verbatim: "−15") }
                        .accessibilityLabel("Subtract 15 seconds")
                    Button { store.adjustRest(by: 15) } label: { Text(verbatim: "+15") }
                        .accessibilityLabel("Add 15 seconds")
                    Button("Skip") { store.skipRest() }
                        .tint(WatchTheme.accent)
                }
                .font(.footnote.weight(.semibold))
                .buttonStyle(.bordered)

                if let setID = store.lastCompletedSetID, let done = completedSet(setID) {
                    RIRPicker(selection: done.rir) { store.setRIR($0, for: setID) }
                        .padding(.top, 4)
                }
            }
        }
    }

    private func completedSet(_ id: String) -> WatchSet? {
        guard let position = workout.position(ofSet: id) else { return nil }
        let set = workout.exercises[position.exerciseIndex].sets[position.setIndex]
        return set.isWarmup ? nil : set
    }
}

/// "How many more reps could you have done?" 0 (failure) to 5+. Optional; tap again to clear.
private struct RIRPicker: View {
    let selection: Int?
    let onSelect: (Int?) -> Void

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 3)

    var body: some View {
        VStack(spacing: 4) {
            Text("Reps left in that set?")
                .font(.caption2)
                .foregroundStyle(.secondary)
            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(0...5, id: \.self) { value in
                    let isSelected = selection == value
                    Button {
                        onSelect(isSelected ? nil : value)
                    } label: {
                        Text(verbatim: value == 5 ? "5+" : "\(value)")
                            .font(.footnote.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .tint(isSelected ? WatchTheme.accent : nil)
                    .accessibilityLabel(value == 0 ? Text("0 – failure") : Text("\(value) reps left"))
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
        }
    }
}

/// All values in a grid: one tap picks one. Opens scrolled to the current value.
private struct ValueGridPicker: View {
    let title: String
    let values: [Double]
    let selection: Double
    let format: (Double) -> String
    let onPick: (Double) -> Void

    @Environment(\.dismiss) private var dismiss
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 3)

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVGrid(columns: columns, spacing: 4) {
                    ForEach(values, id: \.self) { value in
                        let isSelected = abs(value - selection) < 0.001
                        Button {
                            onPick(value)
                            dismiss()
                        } label: {
                            Text(verbatim: format(value))
                                .font(.body.weight(.semibold))
                                .monospacedDigit()
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .tint(isSelected ? WatchTheme.accent : nil)
                        .id(value)
                    }
                }
            }
            .navigationTitle(title)
            .onAppear { proxy.scrollTo(selection, anchor: .center) }
        }
    }
}
