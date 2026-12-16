import SwiftUI

/// The set to do now, shown large under its row: weight with − and +, reps and
/// reps in reserve as buttons to tap, and a big button to check the set off.
struct CurrentSetPanel: View {
    @Bindable var item: SetEntry
    let title: String
    let placeholder: SetSuggestion
    let unit: WeightUnit
    let loadType: LoadType
    /// Weight step in the user's unit.
    let step: Double
    let repRange: ClosedRange<Int>
    let onComplete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title)
                .font(.caption.weight(.semibold))
                .textCase(.uppercase)
                .foregroundStyle(Theme.accent)

            weightRow
            repsPicker
            rirPicker

            Button(action: onComplete) {
                Label("Complete Set", systemImage: "checkmark")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .tint(.green)
            .disabled(shownReps < 1)
        }
        .padding(.vertical, 8)
    }

    // MARK: Weight

    private var shownWeight: Double {
        unit.fromKg(item.weightKg > 0 ? item.weightKg : (placeholder.weightKg ?? 0))
    }

    private var weightCaption: String {
        switch loadType {
        case .weight: unit.symbol
        case .bodyweight: String(localized: "added \(unit.symbol)", comment: "Added weight for a bodyweight exercise, e.g. 'added kg'")
        case .assisted: String(localized: "assistance \(unit.symbol)", comment: "Machine assistance, e.g. 'assistance kg'")
        }
    }

    private var weightRow: some View {
        HStack(spacing: 12) {
            stepButton("minus", label: "Less weight") { changeWeight(by: -step) }
                .disabled(shownWeight <= 0)
            VStack(spacing: 0) {
                Text(Fmt.number(shownWeight))
                    .font(.system(.title, design: .rounded).weight(.semibold))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: shownWeight))
                Text(weightCaption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
            stepButton("plus", label: "More weight") { changeWeight(by: step) }
        }
    }

    private func stepButton(_ symbol: String, label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.title3.weight(.semibold))
                .frame(width: 52, height: 44)
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.roundedRectangle(radius: 12))
        .accessibilityLabel(label)
    }

    private func changeWeight(by delta: Double) {
        let next = max(0, ((shownWeight + delta) / step).rounded() * step)
        withAnimation(.snappy) { item.weightKg = unit.toKg(min(next, 2_000)) }
    }

    // MARK: Reps

    private var shownReps: Int { item.reps > 0 ? item.reps : (placeholder.reps ?? 0) }

    /// From 1 to a bit past the top of the range (further if more was typed in).
    private var repChoices: ClosedRange<Int> {
        1...max(repRange.upperBound + 5, shownReps + 3, 12)
    }

    private var repsPicker: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Reps")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(repChoices, id: \.self) { value in
                            chip(
                                Text(verbatim: "\(value)"),
                                isSelected: value == shownReps,
                                isConfirmed: item.reps > 0,
                                isInRange: repRange.contains(value)
                            ) {
                                withAnimation(.snappy) { item.reps = value }
                            }
                            .accessibilityLabel(Text("\(value) reps"))
                            .id(value)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .onAppear { proxy.scrollTo(max(1, shownReps), anchor: .center) }
            }
        }
    }

    // MARK: Reps in reserve

    private var rirPicker: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Reps left in the tank")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            HStack(spacing: 6) {
                ForEach(0...5, id: \.self) { value in
                    chip(
                        Text(verbatim: value == 5 ? "5+" : "\(value)"),
                        isSelected: item.rir == value,
                        isConfirmed: true,
                        isInRange: false,
                        stretches: true
                    ) {
                        // Tap again to clear it: reps in reserve is optional.
                        withAnimation(.snappy) { item.rir = item.rir == value ? nil : value }
                    }
                    .accessibilityLabel(value == 0 ? Text("0 – failure") : value == 5 ? Text("5+ reps left") : Text("\(value) reps left"))
                }
            }
            Text("0 means you couldn’t have done another rep.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
    }

    // MARK: Chip

    /// A big tap target. `isConfirmed` false shows the suggestion outlined rather than filled.
    private func chip(_ label: Text, isSelected: Bool, isConfirmed: Bool, isInRange: Bool, stretches: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            label
                .font(.headline)
                .monospacedDigit()
                .frame(minWidth: 44, maxWidth: stretches ? .infinity : nil, minHeight: 44)
                .padding(.horizontal, stretches ? 0 : 4)
                .foregroundStyle(isSelected && isConfirmed ? Color.white : Color.primary)
                .background {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(isSelected && isConfirmed ? Theme.accent : Color(uiColor: .tertiarySystemFill))
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(
                            isSelected && !isConfirmed ? Theme.accent : (isInRange ? Theme.accent.opacity(0.25) : .clear),
                            lineWidth: isSelected ? 2 : 1
                        )
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
