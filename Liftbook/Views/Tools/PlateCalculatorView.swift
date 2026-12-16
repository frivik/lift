import SwiftUI

/// Shows which plates to load on each side of the bar for a target weight.
struct PlateCalculatorView: View {
    let initialKg: Double

    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.unit) private var unit: WeightUnit = .localeDefault
    @State private var target: Double = 0
    @State private var bar: Double = 0
    @State private var loaded = false

    var body: some View {
        let plates = PlateSettings.plates(unit)
        let result = PlateCalculator.solve(target: target, bar: bar, plates: plates)
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Text("Target")
                        Spacer()
                        NumberField(value: $target, placeholder: "0", allowsDecimal: true)
                            .frame(width: 100)
                        Text(unit.symbol).foregroundStyle(.secondary)
                    }
                    Stepper(value: $bar, in: 0...60, step: unit == .kg ? 2.5 : 5) {
                        LabeledContent("Bar", value: Fmt.weight(unit.toKg(bar), unit))
                    }
                }

                Section("Each side") {
                    if result.perSide.isEmpty {
                        (target > 0 && target <= bar ? Text("Just the bar.") : Text("Enter a target weight."))
                            .foregroundStyle(.secondary)
                    } else {
                        PlateStackView(plates: result.perSide, unit: unit)
                            .frame(maxWidth: .infinity)
                        Text(grouped(result.perSide))
                            .font(.title3.weight(.semibold))
                            .monospacedDigit()
                    }
                    if !result.isExact && target > bar {
                        Label("Closest you can load: \(Fmt.weight(unit.toKg(result.total), unit)) (\(Fmt.number(result.remainder)) \(unit.symbol) short).", systemImage: "exclamationmark.triangle")
                            .font(.subheadline)
                            .foregroundStyle(.orange)
                    }
                }

                Section {
                    Text("Plates available: \(plates.map { Fmt.number($0) }.formatted(.list(type: .and))) \(unit.symbol). Change them and the default bar in Settings.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Plate Calculator")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                bar = PlateSettings.bar(unit)
                target = (unit.fromKg(initialKg) * 100).rounded() / 100
            }
        }
        .presentationDetents([.medium, .large])
    }

    /// "20 + 10 + 2 × 2.5"
    private func grouped(_ plates: [Double]) -> String {
        var parts: [String] = []
        var index = 0
        while index < plates.count {
            var count = 1
            while index + count < plates.count && plates[index + count] == plates[index] { count += 1 }
            let value = Fmt.number(plates[index])
            parts.append(count > 1 ? "\(count) × \(value)" : value)
            index += count
        }
        return parts.joined(separator: " + ") + " \(unit.symbol)"
    }
}
