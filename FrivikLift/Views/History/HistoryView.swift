import SwiftUI
import SwiftData

struct HistoryView: View {
    @Environment(\.modelContext) private var context
    @AppStorage(SettingsKey.unit) private var unit: WeightUnit = .localeDefault

    @Query(filter: #Predicate<Workout> { $0.endedAt != nil }, sort: \Workout.startedAt, order: .reverse)
    private var workouts: [Workout]

    private struct MonthGroup: Identifiable {
        let month: Date
        let workouts: [Workout]
        var id: Date { month }
    }

    private var groups: [MonthGroup] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: workouts) { workout in
            calendar.dateInterval(of: .month, for: workout.startedAt)?.start ?? workout.startedAt
        }
        return grouped.keys.sorted(by: >).map { month in
            MonthGroup(month: month, workouts: (grouped[month] ?? []).sorted { $0.startedAt > $1.startedAt })
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if workouts.isEmpty {
                    ContentUnavailableView(
                        "No workouts yet",
                        systemImage: "clock.arrow.circlepath",
                        description: Text("Finished workouts show up here.")
                    )
                } else {
                    List {
                        ForEach(groups) { group in
                            Section(group.month.formatted(.dateTime.month(.wide).year())) {
                                ForEach(group.workouts) { workout in
                                    NavigationLink(value: workout) {
                                        WorkoutRow(workout: workout, unit: unit)
                                    }
                                }
                                .onDelete { offsets in
                                    for index in offsets {
                                        context.delete(group.workouts[index])
                                    }
                                    context.saveReportingErrors()
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("History")
            .navigationDestination(for: Workout.self) { workout in
                WorkoutDetailView(workout: workout)
            }
        }
    }
}

struct WorkoutRow: View {
    let workout: Workout
    let unit: WeightUnit

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(workout.name)
                    .font(.headline)
                Spacer()
                Text(workout.startedAt, format: .dateTime.weekday(.abbreviated).day())
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Text(workout.orderedExercises.compactMap { $0.exercise?.displayName }.joined(separator: " · "))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(2)
            HStack(spacing: 14) {
                Label(Fmt.duration(workout.duration), systemImage: "stopwatch")
                Label(Fmt.sets(workout.completedWorkingSets.count), systemImage: "checkmark.circle")
                Label(Fmt.compactWeight(workout.volumeKg, unit), systemImage: "scalemass")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}
