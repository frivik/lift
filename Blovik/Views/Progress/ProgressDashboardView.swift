import SwiftUI
import SwiftData
import Charts

struct ProgressDashboardView: View {
    @AppStorage(SettingsKey.unit) private var unit: WeightUnit = .localeDefault

    @Query(filter: #Predicate<Workout> { $0.endedAt != nil }, sort: \Workout.startedAt, order: .reverse)
    private var workouts: [Workout]

    @Query(sort: \Exercise.name) private var exercises: [Exercise]

    @State private var trendMetric: TrendMetric = .volume

    enum TrendMetric: String, CaseIterable, Identifiable {
        case volume = "Volume"
        case sets = "Sets"
        case workouts = "Workouts"

        var id: String { rawValue }

        var title: String {
            switch self {
            case .volume: String(localized: "Volume", comment: "Chart metric")
            case .sets: String(localized: "Sets", comment: "Chart metric")
            case .workouts: String(localized: "Workouts", comment: "Chart metric")
            }
        }
    }

    private struct LiftTrend: Identifiable {
        let exercise: Exercise
        let sessions: [SessionSummary]
        var id: PersistentIdentifier { exercise.persistentModelID }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                if workouts.isEmpty {
                    ContentUnavailableView(
                        "No data yet",
                        systemImage: "chart.line.uptrend.xyaxis",
                        description: Text("Finish your first workout to see weekly volume, trends and personal records.")
                    )
                    .padding(.top, 80)
                } else {
                    content
                }
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Progress")
            .navigationDestination(for: Exercise.self) { exercise in
                ExerciseDetailView(exercise: exercise)
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        let hardSets = TrainingAnalytics.weeklyHardSets(workouts)
        let buckets = TrainingAnalytics.weeklyBuckets(workouts)
        let monthAgo = Calendar.current.date(byAdding: .day, value: -30, to: .now) ?? .now
        let records = TrainingAnalytics.recentPRs(exercises, since: monthAgo)
        let trends = liftTrends

        VStack(spacing: 16) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                StatTile(title: "Workouts this week", value: "\(buckets.last?.workouts ?? 0)", symbol: "calendar")
                StatTile(title: "Week streak", value: "\(TrainingAnalytics.weekStreak(workouts))", symbol: "flame.fill", tint: .orange)
                StatTile(title: "Volume this week", value: Fmt.compactWeight(buckets.last?.volumeKg ?? 0, unit), symbol: "scalemass.fill", tint: .blue)
                StatTile(title: "PRs in 30 days", value: "\(records.count)", symbol: "trophy.fill", tint: .yellow)
            }

            MuscleVolumeCard(sets: hardSets)

            trendCard(buckets)

            if !trends.isEmpty {
                liftsCard(trends)
            }

            prCard(records)
        }
        .padding()
    }

    // MARK: Trend

    private func trendValue(_ bucket: WeekBucket) -> Double {
        switch trendMetric {
        case .volume: unit.fromKg(bucket.volumeKg)
        case .sets: Double(bucket.sets)
        case .workouts: Double(bucket.workouts)
        }
    }

    private func trendCard(_ buckets: [WeekBucket]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Last 12 weeks").font(.headline)
                Group {
                    switch trendMetric {
                    case .volume: Text("Total weight lifted (weight × reps, \(unit.symbol))")
                    case .sets: Text("Working sets per week")
                    case .workouts: Text("Workouts per week")
                    }
                }
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Picker("Metric", selection: $trendMetric) {
                ForEach(TrendMetric.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            Chart(buckets) { bucket in
                BarMark(
                    x: .value("Week", bucket.start, unit: .weekOfYear),
                    y: .value(trendMetric.rawValue, trendValue(bucket))
                )
                .foregroundStyle(Theme.gradient)
                .cornerRadius(4)
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .weekOfYear, count: 3)) { _ in
                    AxisGridLine()
                    AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                }
            }
            .frame(height: 200)
        }
        .card()
    }

    // MARK: Lifts

    /// The four most frequently trained exercises.
    private var liftTrends: [LiftTrend] {
        let all = exercises.compactMap { exercise -> LiftTrend? in
            guard !exercise.allEntries.isEmpty else { return nil }
            let sessions = ProgressionEngine.sessions(for: exercise)
            return sessions.isEmpty ? nil : LiftTrend(exercise: exercise, sessions: sessions)
        }
        return Array(all.sorted { $0.sessions.count > $1.sessions.count }.prefix(4))
    }

    private func liftsCard(_ trends: [LiftTrend]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Main lifts").font(.headline)
            ForEach(trends) { trend in
                NavigationLink(value: trend.exercise) {
                    liftRow(trend)
                }
                .buttonStyle(.plain)
                if trend.id != trends.last?.id {
                    Divider()
                }
            }
        }
        .card()
    }

    private func liftRow(_ trend: LiftTrend) -> some View {
        let unloaded = trend.sessions.allSatisfy(\.isUnloaded)
        let recent = Array(trend.sessions.suffix(12))
        let values = recent.map { unloaded ? Double($0.maxReps) : unit.fromKg($0.bestE1RM) }
        let first = values.first ?? 0
        let last = values.last ?? 0
        let change = first > 0 ? (last - first) / first : 0
        return HStack(spacing: 12) {
            ExerciseIcon(exercise: trend.exercise, size: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(trend.exercise.displayName)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                Group {
                    if unloaded {
                        Text("Best: \(String(localized: "\(Int(last)) reps"))")
                    } else {
                        Text("e1RM \(Fmt.number(last, maxFractionDigits: 1)) \(unit.symbol)")
                    }
                }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            Spacer(minLength: 8)
            Chart(Array(values.enumerated()), id: \.offset) { item in
                LineMark(x: .value("Session", item.offset), y: .value("Value", item.element))
                    .interpolationMethod(.monotone)
                    .foregroundStyle(trend.exercise.muscle.region.color)
            }
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .chartYScale(domain: .automatic(includesZero: false))
            .frame(width: 80, height: 34)
            Text(values.count < 2 ? "–" : change.formatted(.percent.precision(.fractionLength(0)).sign(strategy: .always(includingZero: false))))
                .font(.caption.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(change > 0.001 ? Color.green : change < -0.001 ? Color.red : Color.secondary)
                .frame(width: 44, alignment: .trailing)
            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .contentShape(Rectangle())
    }

    // MARK: PRs

    private func prCard(_ records: [PRRecord]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Personal records · last 30 days", systemImage: "trophy.fill")
                .font(.headline)
                .foregroundStyle(.primary)
            if records.isEmpty {
                Text("Beat your best estimated 1RM on any exercise and it shows up here.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(records.prefix(8)) { record in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(record.exerciseName)
                                .font(.subheadline.weight(.semibold))
                            Text(record.date, format: .dateTime.day().month(.abbreviated))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(Fmt.set(record.set, unit))
                                .font(.subheadline)
                                .monospacedDigit()
                            Text("e1RM \(Fmt.estimate(record.e1RM, unit))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}

// MARK: - Weekly sets per muscle

struct MuscleVolumeCard: View {
    let sets: [Muscle: Double]

    static func color(for value: Double) -> Color {
        if value < 10 { return Color(red: 0.55, green: 0.62, blue: 0.75) }
        if value <= 20 { return .green }
        return .orange
    }

    var body: some View {
        let maxValue = max(sets.values.max() ?? 0, 24)
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Weekly sets per muscle").font(.headline)
                Text("Last 7 days · shaded band = 10–20 sets")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            VStack(spacing: 7) {
                ForEach(Muscle.allCases) { muscle in
                    let value = sets[muscle] ?? 0
                    HStack(spacing: 10) {
                        Text(muscle.name)
                            .font(.caption)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .frame(width: 82, alignment: .leading)
                        GeometryReader { geometry in
                            let scale = geometry.size.width / maxValue
                            ZStack(alignment: .leading) {
                                Capsule()
                                    .fill(Color(uiColor: .tertiarySystemFill))
                                Rectangle()
                                    .fill(Color.green.opacity(0.18))
                                    .frame(width: 10 * scale)
                                    .offset(x: 10 * scale)
                                Capsule()
                                    .fill(Self.color(for: value))
                                    .frame(width: value > 0 ? max(min(value, maxValue) * scale, 6) : 0)
                            }
                        }
                        .frame(height: 10)
                        Text(Fmt.number(value, maxFractionDigits: 1))
                            .font(.caption.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(value > 0 ? Color.primary : Color.secondary)
                            .frame(width: 30, alignment: .trailing)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(muscle.name): \(Fmt.number(value, maxFractionDigits: 1)) sets")
                }
            }

            HStack(spacing: 14) {
                legend(Self.color(for: 0), "Under 10")
                legend(Self.color(for: 15), "10–20")
                legend(Self.color(for: 25), "Over 20")
            }
            .font(.caption)

            Text("Counts working (non-warm-up) sets: the primary muscle gets 1 set, each secondary muscle ½ set. About 10–20 hard sets per muscle per week is a well-supported range for muscle growth.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .card()
    }

    private func legend(_ color: Color, _ title: LocalizedStringKey) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(title).foregroundStyle(.secondary)
        }
    }
}
