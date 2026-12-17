import SwiftUI
import SwiftData

struct RestPreferences: View {
    @AppStorage(SettingsKey.restMode) private var mode = RestMode.muscle
    @AppStorage(SettingsKey.restCompound) private var compound = Defaults.restCompound
    @AppStorage(SettingsKey.restIsolation) private var isolation = Defaults.restIsolation
    @AppStorage(SettingsKey.autoRest) private var autoRest = Defaults.autoRest
    @AppStorage(SettingsKey.liveActivity) private var liveActivity = Defaults.liveActivity
    @AppStorage(SettingsKey.smartRest) private var smart = false

    var body: some View {
        Section {
            Toggle("Start rest timer after each set", isOn: $autoRest)
            ForEach(RestMode.allCases) { plan in
                Button {
                    plan.apply()
                    WatchBridge.shared.scheduleSync()
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: plan == .efficient ? "bolt.fill" : plan == .muscle ? "figure.strengthtraining.traditional" : "dumbbell.fill")
                            .frame(width: 32, height: 32)
                            .background(Theme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(plan.name).font(.headline).foregroundStyle(Color.primary)
                            HStack(spacing: 4) {
                                Text(Fmt.clock(seconds: plan.compound))
                                Text(verbatim: "·")
                                Text(Fmt.clock(seconds: plan.isolation))
                            }.monospacedDigit().font(.subheadline).foregroundStyle(Color.secondary)
                        }
                        Spacer()
                        if plan == mode {
                            Image(systemName: "checkmark.circle.fill")
                        }
                    }.contentShape(Rectangle())
                }
                .accessibilityAddTraits(plan == mode ? .isSelected : [])
            }
            Stepper(value: $compound, in: 30...600, step: 15) {
                LabeledContent("Compound lifts", value: Fmt.clock(seconds: compound))
            }
            Stepper(value: $isolation, in: 30...600, step: 15) {
                LabeledContent("Isolation lifts", value: Fmt.clock(seconds: isolation))
            }
            Toggle("Smart rest timer", isOn: $smart)
            Toggle("Show timer on Lock Screen", isOn: $liveActivity)
        } header: {
            Text("Rest timer")
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                Text("Compound · isolation. Choosing a mode resets both times. Exercise overrides stay in place.")
                if smart {
                    Text("RIR 0 / 1 / 2 / 3 / 4+ changes rest by +30 / +15 / 0 / −15 / −30 seconds. No rating keeps the base time. These are estimates.")
                }
            }
        }
        .onChange(of: [compound, isolation, smart ? 1 : 0, autoRest ? 1 : 0]) {
            WatchBridge.shared.scheduleSync()
        }
    }
}

struct ExerciseRestControl: View {
    @Bindable var exercise: Exercise
    @Environment(\.modelContext) private var context
    @AppStorage(SettingsKey.restCompound) private var compound = Defaults.restCompound
    @AppStorage(SettingsKey.restIsolation) private var isolation = Defaults.restIsolation
    @AppStorage(SettingsKey.smartRest) private var smart = false

    var body: some View {
        let fallback = exercise.mechanic == .isolation ? isolation : compound
        let seconds = exercise.restOverride ?? fallback
        VStack(alignment: .leading, spacing: 10) {
            Toggle("Custom rest time", isOn: Binding(
                get: { exercise.restOverride != nil },
                set: { update($0 ? fallback : nil) }
            )).font(.headline)
            if exercise.restOverride != nil {
                Stepper(value: Binding(get: { seconds }, set: { update($0) }), in: 30...600, step: 15) {
                    Text(Fmt.clock(seconds: seconds)).font(.system(.title2, design: .rounded, weight: .bold)).monospacedDigit()
                }
            } else {
                LabeledContent("Rest timer", value: Fmt.clock(seconds: fallback)).foregroundStyle(.secondary)
            }
            if smart {
                Text("Smart rest adjusts this base time according to RIR.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func update(_ seconds: Int?) {
        exercise.restOverride = seconds
        context.saveReportingErrors()
        WatchBridge.shared.scheduleSync()
    }
}

struct RestSuggestion: View {
    @Bindable var exercise: Exercise
    let sets: [SetSnapshot]
    @Environment(\.modelContext) private var context
    @AppStorage(SettingsKey.smartRest) private var smart = false
    @State private var applied = false

    var body: some View {
        let base = TrainingSettings.current.restSeconds(for: exercise)
        if smart && RestPlan.suggestLongerRest(sets) {
            if applied {
                Label("Rest time updated", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            } else if base <= 570 {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Reps dropped at the same weight. Try a longer base rest next time?").font(.subheadline)
                    Button {
                        exercise.restOverride = base + 30
                        applied = context.saveReportingErrors()
                        WatchBridge.shared.scheduleSync()
                    } label: {
                        Label("+30 s · \(Fmt.clock(seconds: base + 30))", systemImage: "timer")
                    }.buttonStyle(.bordered)
                }
            }
        }
    }
}
