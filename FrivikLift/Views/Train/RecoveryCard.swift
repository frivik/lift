import SwiftUI
import HealthKit

struct RecoverySnapshot {
    var sleep: TimeInterval = 0
    var hrv: String?
    var pulse: String?

    static let sleepType = HKCategoryType(.sleepAnalysis)
    static let hrvType = HKQuantityType(.heartRateVariabilitySDNN)
    static let pulseType = HKQuantityType(.restingHeartRate)

    static func sleepDuration(_ intervals: [DateInterval], in window: DateInterval) -> TimeInterval {
        var end = window.start
        var total: TimeInterval = 0
        for interval in intervals.sorted(by: { $0.start < $1.start }) {
            let stop = min(window.end, interval.end)
            total += max(0, stop.timeIntervalSince(max(interval.start, end)))
            end = max(end, stop)
        }
        return total
    }

    static func read() async throws -> Self {
        let store = HKHealthStore()
        let calendar = Calendar.current
        let now = Date.now
        let today = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .day, value: -14, to: today)!
        let evening = calendar.date(byAdding: .hour, value: -6, to: today)!
        let noon = calendar.date(bySettingHour: 12, minute: 0, second: 0, of: today)!
        let window = DateInterval(start: evening, end: min(noon, now))
        let filter = HKQuery.predicateForSamples(withStart: evening, end: window.end)
        let query = HKSampleQueryDescriptor(predicates: [.categorySample(type: sleepType, predicate: filter)], sortDescriptors: [])
        let samples = try await query.result(for: store)
        let asleep = samples.compactMap { sample -> DateInterval? in
            guard let stage = HKCategoryValueSleepAnalysis(rawValue: sample.value),
                  HKCategoryValueSleepAnalysis.allAsleepValues.contains(stage) else { return nil }
            return DateInterval(start: sample.startDate, end: sample.endDate)
        }
        func metric(_ type: HKQuantityType, unit: HKUnit, symbol: String) async throws -> String? {
            let filter = HKQuery.predicateForSamples(withStart: start, end: now, options: .strictStartDate)
            let query = HKSampleQueryDescriptor(predicates: [.quantitySample(type: type, predicate: filter)], sortDescriptors: [])
            let samples = try await query.result(for: store)
            let groups = Dictionary(grouping: samples) { calendar.startOfDay(for: $0.startDate) }
            let means = groups.mapValues { group in
                group.reduce(0.0) { $0 + $1.quantity.doubleValue(for: unit) } / Double(group.count)
            }
            guard let value = means[today] else { return nil }
            let label = "\(Int(value.rounded())) \(symbol)"
            let past = means.filter { $0.key < today }.values
            guard past.count >= 5 else { return label }
            let average = past.reduce(0, +) / Double(past.count)
            guard average > 0 else { return label }
            let change = (value / average - 1).formatted(.percent.precision(.fractionLength(0)).sign(strategy: .always()))
            return "\(label) · \(change)"
        }
        return try await Self(sleep: sleepDuration(asleep, in: window),
                              hrv: metric(hrvType, unit: .secondUnit(with: .milli), symbol: "ms"),
                              pulse: metric(pulseType, unit: .count().unitDivided(by: .minute()), symbol: "bpm"))
    }
}

struct RecoverySettings: View {
    @AppStorage("showRecovery") private var enabled = false
    @State private var requesting = false
    @State private var errorText: String?

    var body: some View {
        Section {
            Toggle("Recovery", isOn: Binding(get: { enabled }, set: { on in
                guard on else { enabled = false; errorText = nil; return }
                requesting = true
                Task {
                    defer { requesting = false }
                    do {
                        guard HKHealthStore.isHealthDataAvailable() else { throw HealthService.HealthError.unavailable }
                        try await HKHealthStore().requestAuthorization(toShare: [], read: [
                            RecoverySnapshot.sleepType, RecoverySnapshot.hrvType, RecoverySnapshot.pulseType
                        ])
                        enabled = true
                        errorText = nil
                    } catch { errorText = error.localizedDescription }
                }
            })).disabled(requesting)
            if let errorText { Text(errorText).foregroundStyle(.red) }
        } footer: {
            Text("Show sleep, heart rate variability and resting heart rate from Apple Health. Read only. Training targets stay unchanged.")
        }
    }
}

struct RecoveryCard: View {
    @Environment(\.scenePhase) private var phase
    @State private var data: RecoverySnapshot?
    @State private var feeling = -1
    @State private var day = Date.now

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Recovery", systemImage: "heart.text.square.fill").font(.headline)
            if let data {
                if data.sleep > 0 { LabeledContent("Last night", value: Fmt.duration(data.sleep)) }
                if let hrv = data.hrv { LabeledContent("HRV", value: hrv) }
                if let pulse = data.pulse { LabeledContent("Resting heart rate", value: pulse) }
                if data.hrv == nil && data.pulse == nil && data.sleep == 0 {
                    Text("No data today. Check access in Apple Health.").font(.caption)
                } else if data.hrv != nil || data.pulse != nil {
                    Text("Today vs. the previous 14 days, when available.").font(.caption).foregroundStyle(.secondary)
                }
                Text("How do you feel?").font(.subheadline.bold())
                Picker("How do you feel?", selection: $feeling) {
                    Text("Tired").tag(0)
                    Text("Normal").tag(1)
                    Text("Ready").tag(2)
                }.pickerStyle(.segmented)
                if feeling == 0 { Text("You can adjust the weight before each set.").font(.caption) }
            } else { ProgressView() }
        }
        .card()
        .task(id: phase) {
            guard phase == .active else { return }
            if !Calendar.current.isDateInToday(day) { feeling = -1; day = .now }
            data = (try? await RecoverySnapshot.read()) ?? RecoverySnapshot()
        }
    }
}
