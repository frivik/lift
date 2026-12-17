import SwiftUI
import SwiftData
import Charts

struct ProgressDashboardView: View {
    @AppStorage(SettingsKey.unit) private var unit: WeightUnit = .localeDefault

    @Query(filter: #Predicate<Workout> { $0.endedAt != nil }, sort: \Workout.startedAt, order: .reverse)
    private var workouts: [Workout]

    @Query(sort: \Exercise.name) private var exercises: [Exercise]

    @AppStorage("pinnedExercises") private var pinned = ""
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

            MuscleMap(sets: hardSets, workouts: workouts)

            rirHighlights
            trendCard(buckets)

            liftsCard(trends)

            prCard(records)
        }
        .padding()
    }

    @ViewBuilder
    private var rirHighlights: some View {
        let recent = exercises.compactMap { exercise -> (Exercise, RIRTrack)? in
            guard exercise.allEntries.count >= 2,
                  let track = RIRTrack.series(ProgressionEngine.sessions(for: exercise)).first else { return nil }
            return (exercise, track)
        }.sorted { ($0.1.points.last?.date ?? .distantPast) > ($1.1.points.last?.date ?? .distantPast) }
        if !recent.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Label("RIR history", systemImage: "chart.xyaxis.line").font(.headline)
                ForEach(recent.prefix(3), id: \.0.persistentModelID) { exercise, track in
                    Divider()
                    NavigationLink(value: exercise) {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(exercise.displayName).bold()
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(.secondary)
                            }
                            RIRComparison(track: track, unit: unit)
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            }.card()
        }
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
        let chosen = Set(pinned.components(separatedBy: ","))
        let matches = all.filter { chosen.contains($0.exercise.key) }
        if !matches.isEmpty { return matches }
        return Array(all.sorted { $0.sessions.count > $1.sessions.count }.prefix(4))
    }

    private func liftsCard(_ trends: [LiftTrend]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Main lifts").font(.headline)
                Spacer()
                NavigationLink("Edit") {
                    List {
                        Button("Use most frequent") { pinned = "" }
                        ForEach(exercises.filter { !$0.allEntries.isEmpty }) { exercise in
                            let keys = Set(pinned.split(separator: ",").map(String.init))
                            Button {
                                let updated = keys.symmetricDifference([exercise.key])
                                pinned = updated.sorted().joined(separator: ",")
                            } label: {
                                HStack {
                                    Text(exercise.displayName).foregroundStyle(.primary)
                                    Spacer()
                                    if keys.contains(exercise.key) { Image(systemName: "checkmark") }
                                }
                            }
                        }
                    }.navigationTitle("Main lifts")
                }
            }
            Text("Change over up to 12 sessions").font(.caption).foregroundStyle(.secondary)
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
