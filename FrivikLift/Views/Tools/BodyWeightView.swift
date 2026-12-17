import SwiftUI
import SwiftData
import Charts

/// Body weight log: used for bodyweight and assisted exercises (load, 1RM, volume).
struct BodyWeightView: View {
    @Environment(\.modelContext) private var context
    @AppStorage(SettingsKey.unit) private var unit: WeightUnit = .localeDefault
    @AppStorage(SettingsKey.healthEnabled) private var healthEnabled = false
    @Query(sort: \BodyWeightEntry.date, order: .reverse) private var entries: [BodyWeightEntry]

    @State private var newValue: Double = 0
    @State private var date = Date.now

    var body: some View {
        List {
            Section {
                HStack {
                    NumberField(value: $newValue, placeholder: placeholder, allowsDecimal: true)
                        .frame(width: 110)
                    Text(unit.symbol).foregroundStyle(.secondary)
                    Spacer()
                    Button("Log") { log() }
                        .buttonStyle(.borderedProminent)
                        .disabled(newValue <= 0)
                }
                DatePicker("Date", selection: $date, in: ...Date.now, displayedComponents: [.date])
            } header: {
                Text("Log body weight")
            } footer: {
                if healthEnabled {
                    Text("Frivik Lift uses your latest body weight for pull-ups, dips, push-ups and other bodyweight exercises, so they count toward your volume and estimated 1RM.") + Text(verbatim: " ") + Text("New entries are also saved to Apple Health.")
                } else {
                    Text("Frivik Lift uses your latest body weight for pull-ups, dips, push-ups and other bodyweight exercises, so they count toward your volume and estimated 1RM.")
                }
            }

            if entries.count >= 2 {
                Section("Trend") {
                    Chart(entries.prefix(60)) { entry in
                        LineMark(x: .value("Date", entry.date), y: .value("Weight", unit.fromKg(entry.weightKg)))
                            .foregroundStyle(Theme.accent)
                            .interpolationMethod(.monotone)
                        PointMark(x: .value("Date", entry.date), y: .value("Weight", unit.fromKg(entry.weightKg)))
                            .foregroundStyle(Theme.accent)
                            .symbolSize(20)
                    }
                    .chartYScale(domain: .automatic(includesZero: false))
                    .frame(height: 180)
                    .padding(.vertical, 8)
                }
            }

            Section("History") {
                if entries.isEmpty {
                    Text("No entries yet.").foregroundStyle(.secondary)
                }
                ForEach(entries) { entry in
                    HStack {
                        Text(entry.date, format: .dateTime.day().month(.abbreviated).year())
                        if entry.source == "health" {
                            Image(systemName: "heart.fill")
                                .font(.caption)
                                .foregroundStyle(.pink)
                                .accessibilityLabel("From Apple Health")
                        }
                        Spacer()
                        Text(Fmt.weight(entry.weightKg, unit))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
                .onDelete { offsets in
                    for index in offsets { context.delete(entries[index]) }
                    context.saveReportingErrors()
                    BodyWeightStore.refresh(from: context)
                }
            }
        }
        .navigationTitle("Body Weight")
        .scrollDismissesKeyboard(.interactively)
        .task {
            if healthEnabled { await HealthService.shared.importBodyWeight(context: context) }
        }
    }

    private var placeholder: String {
        entries.first.map { Fmt.number(unit.fromKg($0.weightKg)) } ?? "0"
    }

    private func log() {
        let kg = unit.toKg(newValue)
        BodyWeightStore.log(kg, date: date, context: context)
        HealthService.shared.saveBodyWeight(kg: kg, date: date)
        newValue = 0
        date = .now
        dismissKeyboard()
    }
}
