import SwiftUI
import SwiftData
import Charts

struct ExerciseDetailView: View {
    @Bindable var exercise: Exercise

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.unit) private var unit: WeightUnit = .localeDefault
    @State private var metric: ChartMetric = .estimatedMax
    @State private var showEditor = false
    @State private var confirmDelete = false

    enum ChartMetric: String, CaseIterable, Identifiable {
        case estimatedMax = "Est. 1RM"
        case topSet = "Top Set"
        case volume = "Volume"
        case reps = "Best Reps"

        var id: String { rawValue }

        var title: String {
            switch self {
            case .estimatedMax: String(localized: "Est. 1RM", comment: "Chart metric: estimated one-rep max (short)")
            case .topSet: String(localized: "Top Set", comment: "Chart metric")
            case .volume: String(localized: "Volume", comment: "Chart metric")
            case .reps: String(localized: "Best Reps", comment: "Chart metric")
            }
        }
    }

    private struct ChartPoint: Identifiable {
        let id: Int
        let date: Date
        let value: Double
    }

    var body: some View {
        let sessions = ProgressionEngine.sessions(for: exercise)
        let recommendation = ProgressionEngine.recommend(for: exercise, sessions: sessions, settings: TrainingSettings.current)
        let unloaded = !sessions.isEmpty && sessions.allSatisfy(\.isUnloaded)

        ScrollView {
            VStack(spacing: 16) {
                headerCard
                RecommendationCard(recommendation: recommendation, unit: unit)
                if !sessions.isEmpty {
                    statsGrid(sessions, unloaded: unloaded)
                    chartCard(sessions, unloaded: unloaded)
                    RIRHistory(sessions: sessions, unit: unit)
                    historyCard(sessions)
                }
                ExerciseRestControl(exercise: exercise).card()
                repRangeCard
                loadCard
                notesCard
            }
            .padding()
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle(exercise.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    exercise.isFavorite.toggle()
                } label: {
                    Image(systemName: exercise.isFavorite ? "star.fill" : "star")
                        .foregroundStyle(exercise.isFavorite ? Color.yellow : Color.accentColor)
                }
                .accessibilityLabel(exercise.isFavorite ? Text("Remove from favorites") : Text("Add to favorites"))
                if exercise.isCustom {
                    Menu {
                        Button { showEditor = true } label: { Label("Edit Exercise", systemImage: "pencil") }
                        Button(role: .destructive) { confirmDelete = true } label: { Label("Delete Exercise", systemImage: "trash") }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
        }
        .sheet(isPresented: $showEditor) {
            ExerciseEditorView(exercise: exercise)
        }
        .confirmationDialog("Delete \(exercise.displayName)?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete Exercise", role: .destructive) {
                let doomed = exercise
                let modelContext = context
                dismiss()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    modelContext.delete(doomed)
                    modelContext.saveReportingErrors()
                }
            }
        } message: {
            if sessions.isEmpty {
                Text("This can't be undone.")
            } else {
                Text("This also deletes the \(sessions.count) logged sessions of this exercise. This can't be undone.")
            }
        }
    }

    // MARK: Cards

    private var headerCard: some View {
        HStack(spacing: 14) {
            ExerciseIcon(exercise: exercise, size: 54)
            VStack(alignment: .leading, spacing: 4) {
                Text(exercise.muscle.name)
                    .font(.headline)
                if !exercise.secondary.isEmpty {
                    Text("Also: \(exercise.secondary.map(\.name).formatted(.list(type: .and)))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Text(verbatim: headerDetail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .card()
    }

    private var headerDetail: String {
        var parts = [exercise.equipment.name, exercise.mechanic.name]
        switch exercise.loadType {
        case .weight: break
        case .bodyweight: parts.append(String(localized: "Bodyweight", comment: "Load type, short"))
        case .assisted: parts.append(String(localized: "Assisted", comment: "Load type, short"))
        }
        return parts.joined(separator: " · ")
    }

    private func statsGrid(_ sessions: [SessionSummary], unloaded: Bool) -> some View {
        // Heaviest load; among equal loads, the set with the most reps.
        // For assisted work without a known body weight, the least assistance.
        let direction = exercise.loadType == .assisted ? -1.0 : 1.0
        let heaviest = sessions.flatMap(\.sets).max {
            ($0.loadKg, direction * $0.weightKg, $0.reps) < ($1.loadKg, direction * $1.weightKg, $1.reps)
        }
        let bestE1RM = sessions.map(\.bestE1RM).max() ?? 0
        let bestReps = sessions.map(\.maxReps).max() ?? 0
        let totalSets = sessions.reduce(0) { $0 + $1.sets.count }
        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            if unloaded {
                StatTile(title: "Best set", value: String(localized: "\(bestReps) reps"), symbol: "trophy.fill", tint: .yellow)
                StatTile(title: "Total reps", value: "\(sessions.reduce(0) { $0 + $1.totalReps })", symbol: "sum", tint: .blue)
            } else {
                StatTile(title: "Best est. 1RM", value: Fmt.estimate(bestE1RM, unit), symbol: "trophy.fill", tint: .yellow)
                StatTile(title: exercise.loadType == .assisted ? "Hardest set" : "Heaviest set", value: heaviest.map { Fmt.set($0, unit) } ?? "–", symbol: "scalemass.fill", tint: .blue)
            }
            StatTile(title: "Sessions", value: "\(sessions.count)", symbol: "calendar", tint: .green)
            StatTile(title: "Working sets", value: "\(totalSets)", symbol: "checkmark.circle.fill", tint: .purple)
        }
    }

    private func chartCard(_ sessions: [SessionSummary], unloaded: Bool) -> some View {
        let available: [ChartMetric] = unloaded ? [.reps, .volume] : ChartMetric.allCases
        let active = available.contains(metric) ? metric : available[0]
        let points = sessions.enumerated().map { index, session in
            ChartPoint(id: index, date: session.date, value: value(of: session, metric: active, unloaded: unloaded))
        }
        let values = points.map(\.value)
        let low = values.min() ?? 0
        let high = values.max() ?? 1
        let padding = max((high - low) * 0.15, high * 0.05, 1)
        let domain = max(0, low - padding)...(high + padding)
        let label = active == .volume && unloaded ? String(localized: "Total Reps") : active.title

        return VStack(alignment: .leading, spacing: 12) {
            Text("Progress")
                .font(.headline)
            Picker("Metric", selection: Binding(get: { active }, set: { metric = $0 })) {
                ForEach(available) { item in
                    Text(verbatim: item == .volume && unloaded ? String(localized: "Total Reps") : item.title).tag(item)
                }
            }
            .pickerStyle(.segmented)

            Chart(points) { point in
                AreaMark(
                    x: .value("Date", point.date),
                    yStart: .value("Baseline", domain.lowerBound),
                    yEnd: .value(label, point.value)
                )
                .foregroundStyle(LinearGradient(colors: [Theme.accent.opacity(0.28), Theme.accent.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                .interpolationMethod(.monotone)

                LineMark(x: .value("Date", point.date), y: .value(label, point.value))
                    .foregroundStyle(Theme.accent)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                    .interpolationMethod(.monotone)

                PointMark(x: .value("Date", point.date), y: .value(label, point.value))
                    .foregroundStyle(Theme.accent)
                    .symbolSize(30)
            }
            .chartYScale(domain: domain)
            .frame(height: 220)

            if points.count < 2 {
                Text("Log another session to see a trend.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else if active == .estimatedMax {
                Text(verbatim: estimateFootnote)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .card()
    }

    private var estimateFootnote: String {
        let formula = String(localized: "Estimated 1RM uses the Epley formula on your best set each session (\(unit.symbol)).")
        guard exercise.loadType != .weight else { return formula }
        let share = Int((exercise.bodyweightShare * 100).rounded())
        return formula + " " + String(localized: "Includes \(share) % of your body weight.")
    }

    private func value(of session: SessionSummary, metric: ChartMetric, unloaded: Bool) -> Double {
        switch metric {
        case .estimatedMax: unit.fromKg(session.bestE1RM)
        case .topSet: unit.fromKg(session.topLoadKg)
        case .volume: unloaded ? Double(session.totalReps) : unit.fromKg(session.volumeKg)
        case .reps: Double(session.maxReps)
        }
    }

    private func historyCard(_ sessions: [SessionSummary]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Recent sessions")
                .font(.headline)
            ForEach(sessions.suffix(8).reversed()) { session in
                VStack(alignment: .leading, spacing: 3) {
                    Text(session.date, format: .dateTime.weekday(.abbreviated).day().month(.abbreviated).year())
                        .font(.subheadline.weight(.semibold))
                    Text(session.sets.map { Fmt.set($0, unit) }.joined(separator: "  ·  "))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if session.id != sessions.suffix(8).first?.id {
                    Divider()
                }
            }
        }
        .card()
    }

    private var repRangeCard: some View {
        let range = exercise.repRange
        let defaultRange = TrainingSettings.current.defaultRepRange(for: exercise)
        return VStack(alignment: .leading, spacing: 8) {
            Text("Target rep range")
                .font(.headline)
            Text("Used for progression. The default for this type of exercise is \(Fmt.reps(defaultRange)) reps.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Stepper(value: Binding(
                get: { range.lowerBound },
                set: { newValue in
                    let current = exercise.repRange
                    exercise.repMinOverride = min(newValue, current.upperBound)
                    exercise.repMaxOverride = current.upperBound
                }
            ), in: 1...max(1, range.upperBound)) {
                LabeledContent("Minimum", value: "\(range.lowerBound)")
            }
            Stepper(value: Binding(
                get: { range.upperBound },
                set: { newValue in
                    let current = exercise.repRange
                    exercise.repMinOverride = current.lowerBound
                    exercise.repMaxOverride = max(newValue, current.lowerBound)
                }
            ), in: range.lowerBound...50) {
                LabeledContent("Maximum", value: "\(range.upperBound)")
            }
            if exercise.repMinOverride != nil || exercise.repMaxOverride != nil {
                Button("Reset to default") {
                    exercise.repMinOverride = nil
                    exercise.repMaxOverride = nil
                }
                .font(.subheadline)
            }
        }
        .card()
    }

    private var loadCard: some View {
        let settings = TrainingSettings.current
        let stepUnit = unit == .kg ? 0.25 : 0.5
        let catalogShare = ExerciseCatalog.bodyweightShares[exercise.name]
        return VStack(alignment: .leading, spacing: 10) {
            Text("Load & weight steps")
                .font(.headline)
            Picker("What you enter", selection: Binding(get: { exercise.loadType }, set: { exercise.loadType = $0 })) {
                ForEach(LoadType.allCases) { Text($0.name).tag($0) }
            }
            .pickerStyle(.menu)
            .padding(.leading, -12)
            Text(exercise.loadType.entryHint)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if exercise.loadType != .weight {
                Divider()
                Stepper(value: Binding(
                    get: { Int((exercise.bodyweightShare * 100).rounded()) },
                    set: { exercise.bodyweightFactor = Double($0) / 100 }
                ), in: 0...120) {
                    LabeledContent("Share of body weight", value: "\(Int((exercise.bodyweightShare * 100).rounded())) %")
                }
                Text(bodyWeightCaption(catalogShare: catalogShare, settings: settings))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider()
            Stepper(value: Binding(
                get: { settings.step(for: exercise) },
                set: { exercise.weightStepKg = unit.toKg(max(stepUnit, $0)) }
            ), in: stepUnit...50, step: stepUnit) {
                LabeledContent("Weight step", value: Fmt.weight(unit.toKg(settings.step(for: exercise)), unit))
            }
            HStack {
                Group {
                    if exercise.weightStepKg == nil {
                        Text("Default for “\(StepCategory.of(exercise.equipment, loadType: exercise.loadType).name)” (change it in Settings).")
                    } else {
                        Text("Custom step for this exercise.")
                    }
                }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if exercise.weightStepKg != nil {
                    Spacer()
                    Button("Use default") { exercise.weightStepKg = nil }
                        .font(.caption)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func bodyWeightCaption(catalogShare: Double?, settings: TrainingSettings) -> String {
        var sentences: [String] = []
        if let catalogShare {
            let share = Int((catalogShare * 100).rounded())
            sentences.append(String(localized: "Used to estimate the load you move (research-based default: \(share) %)."))
        } else {
            sentences.append(String(localized: "Used to estimate the load you move."))
        }
        if let bodyWeight = settings.bodyWeightKg {
            let weight = Fmt.estimate(bodyWeight, unit)
            let load = Fmt.estimate(exercise.effectiveLoadKg(entered: 0, bodyWeightKg: bodyWeight), unit)
            sentences.append(exercise.loadType == .assisted
                ? String(localized: "At your body weight of \(weight), one rep without assistance moves about \(load).")
                : String(localized: "At your body weight of \(weight), one rep with nothing added moves about \(load)."))
        } else {
            sentences.append(String(localized: "Log your body weight in Settings to include it in volume and estimated 1RM."))
        }
        return sentences.joined(separator: " ")
    }

    private var notesCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Notes")
                .font(.headline)
            TextField("Setup, cues, seat height…", text: $exercise.notes, axis: .vertical)
                .lineLimit(2...6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}
