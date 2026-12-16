import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(\.modelContext) private var context

    @AppStorage(SettingsKey.unit) private var unit: WeightUnit = .localeDefault
    @AppStorage(SettingsKey.restCompound) private var restCompound = Defaults.restCompound
    @AppStorage(SettingsKey.restIsolation) private var restIsolation = Defaults.restIsolation
    @AppStorage(SettingsKey.autoRest) private var autoRest = Defaults.autoRest
    @AppStorage(SettingsKey.liveActivity) private var liveActivity = Defaults.liveActivity
    @AppStorage(SettingsKey.compoundMin) private var compoundMin = Defaults.compoundMin
    @AppStorage(SettingsKey.compoundMax) private var compoundMax = Defaults.compoundMax
    @AppStorage(SettingsKey.isolationMin) private var isolationMin = Defaults.isolationMin
    @AppStorage(SettingsKey.isolationMax) private var isolationMax = Defaults.isolationMax
    @AppStorage(SettingsKey.healthEnabled) private var healthEnabled = false
    @AppStorage(SettingsKey.watchAutoLaunch) private var watchAutoLaunch = Defaults.watchAutoLaunch
    @AppStorage(SettingsKey.currentBodyWeightKg) private var bodyWeightKg = 0.0

    @Query(filter: #Predicate<Workout> { $0.endedAt != nil }) private var finishedWorkouts: [Workout]

    @State private var exportURL: URL?
    @State private var backupURL: URL?
    @State private var errorMessage: String?
    @State private var infoMessage: String?
    @State private var confirmReset = false
    @State private var importing = false
    @State private var pendingRestore: BackupService.Backup?

    var body: some View {
        NavigationStack {
            Form {
                Section("Units") {
                    Picker("Weight unit", selection: $unit) {
                        Text("Kilograms (kg)").tag(WeightUnit.kg)
                        Text("Pounds (lb)").tag(WeightUnit.lb)
                    }
                }

                Section {
                    NavigationLink {
                        BodyWeightView()
                    } label: {
                        LabeledContent {
                            Text(bodyWeightKg > 0 ? Fmt.weight(bodyWeightKg, unit) : String(localized: "Not set"))
                        } label: {
                            Label("Body weight", systemImage: "figure.stand")
                        }
                    }
                } footer: {
                    Text("Needed for bodyweight and assisted exercises (pull-ups, dips, push-ups…), so they count toward volume and estimated 1RM.")
                }

                Section {
                    ForEach(StepCategory.allCases) { category in
                        StepSetting(category: category, unit: unit)
                            .id("\(category.rawValue)-\(unit.rawValue)")
                    }
                } header: {
                    Text("Weight steps")
                } footer: {
                    Text("The smallest jump you can make with each kind of equipment. Recommendations add at least this much and round to it. You can also set a step per exercise.")
                }

                Section {
                    Stepper(value: $compoundMin, in: 1...max(1, compoundMax)) {
                        LabeledContent("Compound: min reps", value: "\(compoundMin)")
                    }
                    Stepper(value: $compoundMax, in: compoundMin...50) {
                        LabeledContent("Compound: max reps", value: "\(compoundMax)")
                    }
                    Stepper(value: $isolationMin, in: 1...max(1, isolationMax)) {
                        LabeledContent("Isolation: min reps", value: "\(isolationMin)")
                    }
                    Stepper(value: $isolationMax, in: isolationMin...50) {
                        LabeledContent("Isolation: max reps", value: "\(isolationMax)")
                    }
                } header: {
                    Text("Rep ranges")
                } footer: {
                    Text("Used for progression unless you set a custom range on an exercise. Bodyweight exercises use 8–15 and assisted ones 6–12 by default.")
                }

                Section {
                    NavigationLink {
                        PlateSettingsView()
                    } label: {
                        LabeledContent {
                            Text("\(Fmt.number(PlateSettings.bar(unit))) \(unit.symbol) bar")
                        } label: {
                            Label("Bar & plates", systemImage: "circle.circle")
                        }
                    }
                } footer: {
                    Text("Used by the plate calculator and warm-up sets.")
                }

                Section {
                    Toggle("Start rest timer after each set", isOn: $autoRest)
                    Toggle("Show timer on Lock Screen", isOn: $liveActivity)
                    Stepper(value: $restCompound, in: 30...600, step: 15) {
                        LabeledContent("Compound lifts", value: Fmt.clock(seconds: restCompound))
                    }
                    Stepper(value: $restIsolation, in: 30...600, step: 15) {
                        LabeledContent("Isolation lifts", value: Fmt.clock(seconds: restIsolation))
                    }
                } header: {
                    Text("Rest timer")
                } footer: {
                    Text("Resting longer than about 60–90 seconds between sets tends to support more muscle growth than very short rests. In a superset, the timer starts after the last exercise of each round.")
                }

                Section {
                    Toggle(isOn: Binding(get: { healthEnabled }, set: setHealth)) {
                        Label("Apple Health", systemImage: "heart.fill")
                    }
                    if healthEnabled {
                        Button("Save earlier workouts to Health") {
                            Task {
                                let count = await HealthService.shared.saveMissingWorkouts(context: context)
                                infoMessage = count == 0 ? String(localized: "Everything is already in Health.") : String(localized: "Saved \(Fmt.workouts(count)) to Health.")
                            }
                        }
                    }
                } footer: {
                    Text("Saves finished workouts as strength training and syncs your body weight.")
                }

                if WatchBridge.shared.isPaired {
                    Section {
                        Toggle(isOn: $watchAutoLaunch) {
                            Label("Open on Apple Watch", systemImage: "applewatch")
                        }
                    } header: {
                        Text("Apple Watch")
                    } footer: {
                        Text("Starting a workout on your iPhone opens Liftbook on your watch, so you can check off sets there and see your heart rate. Workouts tracked on the watch are saved to Health with heart rate and calories.")
                    }
                }

                Section {
                    NavigationLink {
                        ScienceView()
                    } label: {
                        Label("The science behind Liftbook", systemImage: "graduationcap.fill")
                    }
                }

                Section {
                    Label {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Your data stays with you")
                                .font(.subheadline.weight(.semibold))
                            Text("Liftbook has no account, no ads and no tracking, and it never connects to the internet. Your workouts stay on this iPhone, your Apple Watch and, if you turn it on, in Apple Health. Nothing is sent to us or anyone else.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: "lock.shield.fill")
                            .foregroundStyle(.green)
                    }
                } header: {
                    Text("Privacy")
                } footer: {
                    Text("You can check this yourself: turn on the App Privacy Report in Settings → Privacy & Security. Liftbook won't appear with any website or server.")
                }

                dataSection

                Section {
                    LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")
                    LabeledContent("Price", value: String(localized: "Free, forever"))
                }
            }
            .navigationTitle("Settings")
            .alert("Something went wrong", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
            .alert("Done", isPresented: Binding(get: { infoMessage != nil }, set: { if !$0 { infoMessage = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(infoMessage ?? "")
            }
            .confirmationDialog("Delete all workouts?", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Delete \(finishedWorkouts.count) Workouts", role: .destructive) {
                    for workout in finishedWorkouts {
                        context.delete(workout)
                    }
                    try? context.save()
                    exportURL = nil
                    backupURL = nil
                }
            } message: {
                Text("This permanently deletes your whole training history. Exercises, routines and body weight are kept. This can't be undone.")
            }
            .confirmationDialog("Restore this backup?", isPresented: Binding(get: { pendingRestore != nil }, set: { if !$0 { pendingRestore = nil } }), titleVisibility: .visible) {
                Button("Replace My Data", role: .destructive) { restorePending() }
            } message: {
                if let backup = pendingRestore {
                    Text("The backup from \(backup.exportedAt.formatted(date: .abbreviated, time: .shortened)) has \(Fmt.workouts(backup.workouts.count)) and \(Fmt.routines(backup.routines.count)). It replaces all workouts, routines and body weight entries on this iPhone. This can't be undone.")
                }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
                switch result {
                case .success(let url):
                    loadBackup(from: url)
                case .failure(let error):
                    errorMessage = error.localizedDescription
                }
            }
            .onChange(of: finishedWorkouts.count) {
                exportURL = nil
                backupURL = nil
            }
        }
    }

    // MARK: Data

    private var dataSection: some View {
        Section {
            if let backupURL {
                ShareLink(item: backupURL) {
                    Label("Share backup file", systemImage: "square.and.arrow.up")
                }
            } else {
                Button {
                    do {
                        backupURL = try BackupService.writeBackup(context: context)
                    } catch {
                        errorMessage = error.localizedDescription
                    }
                } label: {
                    Label("Back up all data", systemImage: "externaldrive.fill.badge.timemachine")
                }
            }
            Button {
                importing = true
            } label: {
                Label("Restore from backup…", systemImage: "arrow.counterclockwise")
            }
            if let exportURL {
                ShareLink(item: exportURL) {
                    Label("Share CSV export", systemImage: "square.and.arrow.up")
                }
            } else {
                Button {
                    do {
                        exportURL = try DataExporter.writeCSV(for: finishedWorkouts)
                    } catch {
                        errorMessage = error.localizedDescription
                    }
                } label: {
                    Label("Export workouts as CSV", systemImage: "tablecells")
                }
                .disabled(finishedWorkouts.isEmpty)
            }
            Button(role: .destructive) {
                confirmReset = true
            } label: {
                Label("Delete all workouts", systemImage: "trash")
            }
            .disabled(finishedWorkouts.isEmpty)
        } header: {
            Text("Your data")
        } footer: {
            Text("Your data lives only on your devices, so save a backup now and then to Files or iCloud Drive; you can restore it on any iPhone. The CSV is for spreadsheets.")
        }
    }

    private func loadBackup(from url: URL) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            pendingRestore = try BackupService.decode(data)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func restorePending() {
        guard let backup = pendingRestore else { return }
        pendingRestore = nil
        do {
            let summary = try BackupService.restore(backup, context: context)
            let parts = [Fmt.workouts(summary.workouts), Fmt.routines(summary.routines), Fmt.bodyWeights(summary.bodyWeights)]
            infoMessage = String(localized: "Restored \(parts.formatted(.list(type: .and))).")
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: Health

    private func setHealth(_ on: Bool) {
        guard on else {
            healthEnabled = false
            return
        }
        Task {
            do {
                try await HealthService.shared.requestAuthorization()
                healthEnabled = true
                await HealthService.shared.importBodyWeight(context: context)
            } catch {
                healthEnabled = false
                errorMessage = error.localizedDescription
            }
        }
    }
}

/// Stepper for one equipment category's weight step, in the current unit.
private struct StepSetting: View {
    let category: StepCategory
    let unit: WeightUnit

    @AppStorage private var value: Double

    init(category: StepCategory, unit: WeightUnit) {
        self.category = category
        self.unit = unit
        let key = unit == .kg ? category.keys().kg : category.keys().lb
        _value = AppStorage(wrappedValue: category.defaultStep(unit), key)
    }

    var body: some View {
        let increment = unit == .kg ? 0.25 : 0.5
        Stepper(value: $value, in: increment...(unit == .kg ? 20 : 45), step: increment) {
            LabeledContent {
                Text(verbatim: "\(Fmt.number(value)) \(unit.symbol)")
            } label: {
                Label(category.name, systemImage: category.symbol)
            }
        }
    }
}

/// Bar weight and which plates are available, per unit.
struct PlateSettingsView: View {
    @AppStorage(SettingsKey.unit) private var unit: WeightUnit = .localeDefault
    @AppStorage(SettingsKey.barKg) private var barKg = Defaults.barKg
    @AppStorage(SettingsKey.barLb) private var barLb = Defaults.barLb
    @AppStorage(SettingsKey.platesKg) private var platesKg = PlateSettings.encode(PlateSettings.defaultEnabled(.kg))
    @AppStorage(SettingsKey.platesLb) private var platesLb = PlateSettings.encode(PlateSettings.defaultEnabled(.lb))

    var body: some View {
        Form {
            Section {
                if unit == .kg {
                    Stepper(value: $barKg, in: 0...40, step: 2.5) {
                        LabeledContent("Bar", value: "\(Fmt.number(barKg)) kg")
                    }
                } else {
                    Stepper(value: $barLb, in: 0...90, step: 5) {
                        LabeledContent("Bar", value: "\(Fmt.number(barLb)) lb")
                    }
                }
            } footer: {
                Text("A standard Olympic bar weighs 20 kg (45 lb); women's bars 15 kg (35 lb).")
            }
            Section("Plates you have") {
                ForEach(PlateSettings.standardPlates(unit), id: \.self) { plate in
                    Toggle(String("\(Fmt.number(plate)) \(unit.symbol)"), isOn: Binding(
                        get: { enabled.contains(plate) },
                        set: { isOn in
                            var list = enabled.filter { $0 != plate }
                            if isOn { list.append(plate) }
                            let encoded = PlateSettings.encode(list)
                            if unit == .kg { platesKg = encoded } else { platesLb = encoded }
                        }
                    ))
                }
            }
        }
        .navigationTitle("Bar & Plates")
    }

    private var enabled: [Double] {
        PlateSettings.decode(unit == .kg ? platesKg : platesLb)
    }
}
