import SwiftUI

struct SetRow: View {
    @Environment(AppState.self) private var appState
    @Bindable var item: SetEntry
    let label: String
    let previous: String
    let placeholder: SetSuggestion
    let unit: WeightUnit
    var loadType: LoadType = .weight
    let isPR: Bool
    let onToggleWarmup: () -> Void
    let onComplete: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button(action: onToggleWarmup) {
                Text(label)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(item.isWarmup ? Color.orange : Color.primary)
                    .frame(width: 30, height: 30)
                    .background(Color(uiColor: .tertiarySystemFill), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(alignment: .topTrailing) {
                        if isPR {
                            Image(systemName: "trophy.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(.yellow)
                                .offset(x: 5, y: -5)
                        }
                    }
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(item.isWarmup ? Text("Warm-up set. Double tap to make it a working set.") : Text("Set \(label). Double tap to mark as warm-up."))

            Text(previous)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, alignment: .leading)

            NumberField(value: weightBinding, placeholder: weightPlaceholder, allowsDecimal: true)
                .frame(width: 64)
                .accessibilityLabel(weightAccessibilityLabel)

            NumberField(value: repsBinding, placeholder: placeholder.reps.map { "\($0)" } ?? "–", allowsDecimal: false)
                .frame(width: 48)
                .accessibilityLabel("Reps")

            rirMenu
                .frame(width: 40)

            Button(action: onComplete) {
                Image(systemName: item.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(item.isCompleted ? Color.green : Color.secondary)
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.borderless)
            .frame(width: 32)
            .accessibilityLabel(item.isCompleted ? Text("Completed. Double tap to undo.") : Text("Mark set complete"))
        }
        .padding(.vertical, 2)
        .onChange(of: item.rir) { _, value in
            appState.restTimer.updateRIR(value, for: WatchBridge.id(of: item))
        }
    }

    private var weightAccessibilityLabel: String {
        switch loadType {
        case .weight: String(localized: "Weight in \(unit.symbol)")
        case .bodyweight: String(localized: "Added weight in \(unit.symbol)")
        case .assisted: String(localized: "Assistance in \(unit.symbol)")
        }
    }

    private var weightPlaceholder: String {
        guard let weight = placeholder.weightKg, weight > 0 else { return "–" }
        return Fmt.weight(weight, unit, showUnit: false)
    }

    private var weightBinding: Binding<Double> {
        Binding(
            get: { unit.fromKg(item.weightKg) },
            set: { item.enteredZeroWeight = $0 == 0; item.weightKg = unit.toKg(min(max($0, 0), 2_000)) }
        )
    }

    private var repsBinding: Binding<Double> {
        Binding(
            get: { Double(item.reps) },
            set: { item.reps = Int(min(max($0, 0), 999).rounded()) }
        )
    }

    private var rirMenu: some View {
        Menu {
            Picker("Reps in reserve", selection: $item.rir) {
                Text("Not recorded").tag(Int?.none)
                ForEach(0...5, id: \.self) { value in
                    Group {
                        if value == 0 {
                            Text("0 – failure")
                        } else if value == 5 {
                            Text("5+ reps left")
                        } else {
                            Text("\(value) reps left")
                        }
                    }
                        .tag(Int?.some(value))
                }
            }
        } label: {
            Text(item.rir.map { $0 >= 5 ? "5+" : "\($0)" } ?? "–")
                .font(.subheadline.weight(.medium))
                .monospacedDigit()
                .frame(width: 40, height: 32)
                .background(Color(uiColor: .tertiarySystemFill), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .foregroundStyle(item.rir == nil ? Color.secondary : Color.primary)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel("Reps in reserve")
    }
}
