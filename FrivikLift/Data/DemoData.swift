#if DEBUG
import Foundation
import SwiftData

/// Debug-only sample history (six weeks of push/pull/legs) for trying out charts and
/// recommendations. Launch with the argument `-seedDemoData` on an empty database.
/// Not compiled into release builds.
enum DemoData {
    private struct Plan {
        let key: String
        var weight: Double
        var reps: [Int]
        let range: ClosedRange<Int>
        let step: Double
        /// Stop progressing for the last N sessions (to demo plateau detection).
        var stallLast: Int = 0
    }

    @MainActor
    static func seedIfRequested(into context: ModelContext) {
        guard ProcessInfo.processInfo.arguments.contains("-seedDemoData") else { return }
        let existing = (try? context.fetchCount(FetchDescriptor<Workout>())) ?? 0
        guard existing == 0 else { return }

        let exercises = (try? context.fetch(FetchDescriptor<Exercise>())) ?? []
        let byKey = Dictionary(exercises.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })

        var days: [(name: String, offset: Int, plans: [Plan])] = [
            (String(localized: "Push Day"), 0, [
                Plan(key: "barbell-bench-press", weight: 60, reps: [8, 7, 6], range: 6...10, step: 2.5),
                Plan(key: "overhead-press", weight: 37.5, reps: [7, 6, 6], range: 6...10, step: 2.5),
                Plan(key: "triceps-pushdown", weight: 25, reps: [11, 10, 10], range: 10...15, step: 2.5),
                Plan(key: "dumbbell-lateral-raise", weight: 8, reps: [12, 11, 10], range: 10...15, step: 2),
            ]),
            (String(localized: "Pull Day"), 2, [
                Plan(key: "pull-up", weight: 0, reps: [9, 8, 8], range: 8...15, step: 2.5),
                Plan(key: "barbell-row", weight: 50, reps: [8, 8, 7], range: 6...10, step: 2.5),
                Plan(key: "barbell-curl", weight: 25, reps: [11, 10, 10], range: 10...15, step: 2.5),
                Plan(key: "face-pull", weight: 17.5, reps: [13, 12, 12], range: 10...15, step: 2.5),
            ]),
            (String(localized: "Leg Day"), 4, [
                Plan(key: "back-squat", weight: 80, reps: [8, 7, 7], range: 6...10, step: 2.5, stallLast: 3),
                Plan(key: "romanian-deadlift", weight: 70, reps: [8, 8, 7], range: 6...10, step: 2.5),
                Plan(key: "leg-extension", weight: 40, reps: [12, 11, 10], range: 10...15, step: 5),
                Plan(key: "standing-calf-raise", weight: 60, reps: [12, 12, 11], range: 10...15, step: 5),
            ]),
        ]

        let calendar = Calendar.current
        let weeks = 6
        let firstDay = calendar.date(byAdding: .day, value: -(weeks * 7) + 1, to: calendar.startOfDay(for: .now)) ?? .now

        // Body weight, slowly rising from 79 to 80 kg.
        for week in 0...weeks {
            if let date = calendar.date(byAdding: .day, value: week * 7, to: firstDay), date <= .now {
                context.insert(BodyWeightEntry(date: date, weightKg: ((79 + Double(week) / Double(weeks)) * 10).rounded() / 10))
            }
        }

        // One routine per day, in rotation order.
        var routines: [String: Routine] = [:]
        for (index, day) in days.enumerated() {
            let routine = Routine(name: day.name, order: index)
            context.insert(routine)
            var items: [RoutineItem] = []
            for (planIndex, plan) in day.plans.enumerated() {
                guard let exercise = byKey[plan.key] else { continue }
                let item = RoutineItem(order: planIndex, targetSets: plan.reps.count)
                context.insert(item)
                item.exercise = exercise
                items.append(item)
            }
            // Demo superset: the last two exercises of each day.
            if items.count >= 2 {
                items[items.count - 1].supersetGroup = 1
                items[items.count - 2].supersetGroup = 1
            }
            routine.items = items
            routines[day.name] = routine
        }

        for week in 0..<weeks {
            for dayIndex in days.indices {
                guard let day = calendar.date(byAdding: .day, value: week * 7 + days[dayIndex].offset, to: firstDay),
                      let start = calendar.date(bySettingHour: 18, minute: 0, second: 0, of: day),
                      start < .now else { continue }

                let workout = Workout(name: days[dayIndex].name, startedAt: start)
                context.insert(workout)
                workout.endedAt = start.addingTimeInterval(62 * 60)
                workout.routine = routines[days[dayIndex].name]
                let bodyWeight = ((79 + Double(week) / Double(weeks)) * 10).rounded() / 10

                for planIndex in days[dayIndex].plans.indices {
                    let plan = days[dayIndex].plans[planIndex]
                    guard let exercise = byKey[plan.key] else { continue }
                    WorkoutBuilder.addExercise(exercise, to: workout, setCount: plan.reps.count, context: context)
                    guard let entry = workout.orderedExercises.last else { continue }
                    for (setIndex, item) in entry.orderedSets.enumerated() {
                        item.weightKg = plan.weight
                        item.reps = plan.reps[setIndex]
                        item.rir = setIndex == plan.reps.count - 1 ? 1 : 2
                        item.isCompleted = true
                        item.completedAt = start.addingTimeInterval(Double(planIndex * 15 + setIndex * 3) * 60)
                        if exercise.loadType != .weight { item.bodyWeightKg = bodyWeight }
                    }
                    let isStalling = plan.stallLast > 0 && week >= weeks - plan.stallLast
                    if !isStalling {
                        progress(&days[dayIndex].plans[planIndex])
                    }
                }
            }
        }
        context.saveReportingErrors()
        BodyWeightStore.refresh(from: context)
    }

    /// Double progression: add a rep to the two weakest sets; once all sets hit the top, add load.
    private static func progress(_ plan: inout Plan) {
        if plan.reps.allSatisfy({ $0 >= plan.range.upperBound }) {
            plan.weight += plan.step
            plan.reps = plan.reps.map { _ in plan.range.lowerBound }
            return
        }
        for _ in 0..<2 {
            if let index = plan.reps.indices.min(by: { plan.reps[$0] < plan.reps[$1] }),
               plan.reps[index] < plan.range.upperBound {
                plan.reps[index] += 1
            }
        }
    }
}
#endif
