import SwiftUI

/// The set to do now, shown in the active card: weight with − and +, reps and
/// reps in reserve as buttons to tap, and a big button to check the set off.
struct CurrentSetPanel: View {
    @Bindable var item: SetEntry
    let previous: String
    let placeholder: SetSuggestion
    let unit: WeightUnit
    let loadType: LoadType
    /// Weight step in the user's unit.
    let step: Double
    let repRange: ClosedRange<Int>
    let onComplete: () -> Void
    @AppStorage("showRIR") private var showRIR = true
    @State private var editingWeight = false
    @State private var draft = ""

    private var parsedWeight: Double? {
        guard let value = Double(draft.replacingOccurrences(of: ",", with: ".")),
              value.isFinite, (0...2000).contains(value) else { return nil }
        return value
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(spacing: 4) {
                weightRow
                if previous != "–" {
                    Text("Last time: \(previous)")
                        .font(.caption.weight(.medium)).monospacedDigit()
                        .foregroundStyle(.white.opacity(0.82))
                }
            }
            .padding(12)
            .foregroundStyle(.white)
            .background(Theme.workoutGradient, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            repsPicker
            if showRIR { rirPicker }

            Button(action: onComplete) {
                Label("Complete Set", systemImage: "checkmark")
                    .font(.headline)
                    .foregroundStyle(Theme.plum)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Theme.gradient, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
            .opacity(shownReps < 1 ? 0.5 : 1)
            .disabled(shownReps < 1)
        }
        .padding(.vertical, 2)
    }

    // MARK: Weight

    private var shownWeight: Double {
        unit.fromKg(item.hasEnteredWeight ? item.weightKg : (placeholder.weightKg ?? 0))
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
            Button {
                draft = Fmt.number(shownWeight)
                editingWeight = true
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(Fmt.number(shownWeight))
                        .font(.system(size: 44, weight: .bold, design: .rounded))
                        .monospacedDigit().lineLimit(1).minimumScaleFactor(0.55)
                        .contentTransition(.numericText(value: shownWeight))
                    Text(weightCaption).font(.subheadline.bold()).foregroundStyle(.white.opacity(0.84))
                }.overlay(alignment: .topTrailing) {
                    Image(systemName: "pencil").font(.caption2).foregroundStyle(.white.opacity(0.75))
                        .offset(x: 4, y: 3)
                }.frame(maxWidth: .infinity)
            }
            .buttonStyle(.plain)
            .alert(weightCaption, isPresented: $editingWeight) {
                TextField(weightCaption, text: $draft).keyboardType(.decimalPad)
                Button("Save") { if let value = parsedWeight { enterWeight(value) } }
                    .disabled(parsedWeight == nil)
                Button("Cancel", role: .cancel) {}
            }
            stepButton("plus", label: "More weight") { changeWeight(by: step) }
        }
    }

    private func stepButton(_ symbol: String, label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.title3.weight(.semibold))
                .frame(width: 46, height: 46)
                .background(.white.opacity(0.15), in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func enterWeight(_ value: Double) {
        item.enteredZeroWeight = value == 0
        item.weightKg = unit.toKg(value)
    }

    private func changeWeight(by delta: Double) {
        let next = max(0, ((shownWeight + delta) / step).rounded() * step)
        withAnimation(.snappy) { enterWeight(min(next, 2_000)) }
    }

    // MARK: Reps

    private var shownReps: Int { item.reps > 0 ? item.reps : (placeholder.reps ?? 0) }

    /// From 1 to a bit past the top of the range (further if more was typed in).
    private var repChoices: ClosedRange<Int> {
        1...max(repRange.upperBound + 5, shownReps + 3, 12)
    }

    private var repsPicker: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Reps").foregroundStyle(Color.primary)
                Spacer()
                if !item.isWarmup {
                    Text(Fmt.reps(repRange)).monospacedDigit()
                }
            }
            .font(.subheadline.weight(.semibold))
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
            HStack {
                Text("RIR").foregroundStyle(Color.primary)
                Spacer()
                Text("Reps left in the tank").font(.caption)
            }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            HStack(spacing: 6) {
                ForEach(0...5, id: \.self) { value in
                    chip(
                        Text(verbatim: value == 5 ? "5+" : "\(value)"),
                        isSelected: item.rir == value,
                        isConfirmed: true,
                        isInRange: false,
                        stretches: true,
                        ratingTint: [Color.red, .orange, .green, .teal, .blue, .indigo][value]
                    ) {
                        // Tap again to clear it: reps in reserve is optional.
                        withAnimation(.snappy) { item.rir = item.rir == value ? nil : value }
                    }
                    .accessibilityLabel(value == 0 ? Text("0 – failure") : value == 5 ? Text("5+ reps left") : Text("\(value) reps left"))
                }
            }
            Text("0 means you couldn’t have done another rep.")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: Chip

    /// A big tap target. `isConfirmed` false shows the suggestion outlined rather than filled.
    private func chip(_ label: Text, isSelected: Bool, isConfirmed: Bool, isInRange: Bool, stretches: Bool = false, ratingTint: Color? = nil, action: @escaping () -> Void) -> some View {
        let tint = ratingTint ?? Theme.accent
        return Button(action: action) {
            label
                .font(.headline)
                .monospacedDigit()
                .frame(minWidth: stretches ? 0 : 44, maxWidth: stretches ? .infinity : nil, minHeight: 44)
                .padding(.horizontal, stretches ? 0 : 4)
                .foregroundStyle(isSelected && ratingTint == nil ? Theme.plum : Color.primary)
                .background {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(isSelected ? (ratingTint?.opacity(0.23) ?? (isConfirmed ? tint : Color(red: 1, green: 0.85, blue: 0.77))) : Color(uiColor: .tertiarySystemFill))
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(
                            isSelected ? tint : (isInRange ? Theme.accent.opacity(0.22) : .clear),
                            lineWidth: isSelected ? 2 : 1
                        )
                }
                .overlay(alignment: .bottom) {
                    if let ratingTint {
                        Capsule().fill(ratingTint).frame(width: 15, height: 3).padding(.bottom, 5)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
