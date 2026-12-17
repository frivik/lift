import Foundation
import SwiftData

/// All structural edits to workouts and routines go through here so ordering stays consistent.
/// Models are inserted into the context before relationships are set (required by SwiftData).
@MainActor
enum WorkoutBuilder {
    static func activeWorkout(in context: ModelContext) -> Workout? {
        var descriptor = FetchDescriptor<Workout>(
            predicate: #Predicate { $0.endedAt == nil },
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)]
        )
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }

    /// A new workout, optionally copying the exercises (and supersets) of an earlier workout.
    @discardableResult
    static func newWorkout(from template: Workout?, context: ModelContext) -> Workout {
        let workout = Workout(name: template?.name ?? Workout.defaultName())
        context.insert(workout)
        if let template {
            workout.routine = template.routine
            for old in template.orderedExercises {
                guard let exercise = old.exercise else { continue }
                let entry = addExercise(exercise, to: workout, setCount: max(1, old.completedWorkingSets.count), context: context)
                entry.supersetGroup = old.supersetGroup
            }
        }
        context.saveReportingErrors()
        return workout
    }

    /// A new workout from a routine, with each exercise's planned number of sets.
    @discardableResult
    static func newWorkout(from routine: Routine, context: ModelContext) -> Workout {
        let workout = Workout(name: routine.name.isEmpty ? Workout.defaultName() : routine.name)
        context.insert(workout)
        workout.routine = routine
        for item in routine.orderedItems {
            guard let exercise = item.exercise else { continue }
            let entry = addExercise(exercise, to: workout, setCount: max(1, item.targetSets), context: context)
            entry.supersetGroup = item.supersetGroup
        }
        context.saveReportingErrors()
        return workout
    }

    @discardableResult
    static func addExercise(_ exercise: Exercise, to workout: Workout, setCount: Int, context: ModelContext) -> WorkoutExercise {
        let entry = WorkoutExercise(order: (workout.allExercises.map(\.order).max() ?? -1) + 1)
        context.insert(entry)
        entry.exercise = exercise
        workout.exercises = workout.allExercises + [entry]
        var sets: [SetEntry] = []
        for index in 0..<max(1, setCount) {
            let item = SetEntry(order: index)
            context.insert(item)
            sets.append(item)
        }
        entry.sets = sets
        return entry
    }

    @discardableResult
    static func addSet(to entry: WorkoutExercise, context: ModelContext) -> SetEntry {
        let item = SetEntry(order: (entry.allSets.map(\.order).max() ?? -1) + 1)
        context.insert(item)
        entry.sets = entry.allSets + [item]
        return item
    }

    /// Checks a set off. Bodyweight and assisted sets remember the current body weight.
    static func markCompleted(_ item: SetEntry, at date: Date = .now) {
        if let exercise = item.exercise, exercise.loadType != .weight {
            item.bodyWeightKg = BodyWeightStore.currentKg
        }
        item.isCompleted = true
        item.completedAt = date
    }

    static func delete(_ doomed: [SetEntry], from entry: WorkoutExercise, context: ModelContext) {
        let ids = Set(doomed.map(\.persistentModelID))
        entry.sets = entry.allSets.filter { !ids.contains($0.persistentModelID) }
        for item in doomed {
            context.delete(item)
        }
        for (index, item) in entry.orderedSets.enumerated() {
            item.order = index
        }
    }

    static func remove(_ entry: WorkoutExercise, from workout: Workout, context: ModelContext) {
        let id = entry.persistentModelID
        let group = entry.supersetGroup
        workout.exercises = workout.allExercises.filter { $0.persistentModelID != id }
        context.delete(entry)
        for (index, item) in workout.orderedExercises.enumerated() {
            item.order = index
        }
        if let group { dissolveIfSingle(group, in: workout.allExercises) }
    }

    static func move(_ entry: WorkoutExercise, in workout: Workout, by offset: Int) {
        var list = workout.orderedExercises
        guard let from = list.firstIndex(where: { $0.persistentModelID == entry.persistentModelID }) else { return }
        let to = from + offset
        guard list.indices.contains(to) else { return }
        list.swapAt(from, to)
        for (index, item) in list.enumerated() {
            item.order = index
        }
    }

    // MARK: Supersets

    /// Joins `entry` and the exercise after it into one superset.
    static func supersetWithNext(_ entry: WorkoutExercise, in workout: Workout) {
        let list = workout.orderedExercises
        guard let index = list.firstIndex(where: { $0.persistentModelID == entry.persistentModelID }),
              let next = list[safe: index + 1] else { return }
        let group = entry.supersetGroup ?? next.supersetGroup ?? ((list.compactMap(\.supersetGroup).max() ?? 0) + 1)
        let old = [entry.supersetGroup, next.supersetGroup].compactMap { $0 }.filter { $0 != group }
        for item in list where item.supersetGroup.map(old.contains) == true {
            item.supersetGroup = group
        }
        entry.supersetGroup = group
        next.supersetGroup = group
    }

    static func removeFromSuperset(_ entry: WorkoutExercise, in workout: Workout) {
        guard let group = entry.supersetGroup else { return }
        entry.supersetGroup = nil
        dissolveIfSingle(group, in: workout.allExercises)
    }

    private static func dissolveIfSingle(_ group: Int, in entries: [WorkoutExercise]) {
        let members = entries.filter { $0.supersetGroup == group }
        if members.count == 1 { members[0].supersetGroup = nil }
    }

    /// Exercises in the same superset as `entry`, in order (just `entry` if none).
    static func supersetMembers(of entry: WorkoutExercise) -> [WorkoutExercise] {
        guard let group = entry.supersetGroup, let workout = entry.workout else { return [entry] }
        return workout.orderedExercises.filter { $0.supersetGroup == group }
    }

    /// Rest only after the last exercise of a superset round.
    static func shouldRest(after entry: WorkoutExercise) -> Bool {
        supersetMembers(of: entry).last?.persistentModelID == entry.persistentModelID
    }

    // MARK: Warm-ups

    /// Replaces unchecked warm-up sets with a ramp up to `workingKg`. Returns the number added.
    @discardableResult
    static func addWarmups(to entry: WorkoutExercise, workingKg: Double, settings: TrainingSettings, context: ModelContext) -> Int {
        guard let exercise = entry.exercise else { return 0 }
        let unit = settings.unit
        let usesBar = [.barbell, .ezBar, .trapBar, .smith].contains(exercise.equipment)
        let plan = WarmupPlanner.plan(
            working: unit.fromKg(workingKg),
            step: settings.step(for: exercise),
            bar: exercise.equipment == .barbell ? PlateSettings.bar(unit) : nil,
            isCompound: exercise.mechanic == .compound || usesBar
        )
        let stale = entry.allSets.filter { $0.isWarmup && !$0.isCompleted }
        if !stale.isEmpty { delete(stale, from: entry, context: context) }
        guard !plan.isEmpty else { return 0 }

        let existing = entry.orderedSets
        var created: [SetEntry] = []
        for (index, set) in plan.enumerated() {
            let item = SetEntry(order: index, weightKg: unit.toKg(set.weight), reps: set.reps, isWarmup: true)
            context.insert(item)
            created.append(item)
        }
        for (offset, item) in existing.enumerated() {
            item.order = plan.count + offset
        }
        entry.sets = created + existing
        return plan.count
    }

    // MARK: Finishing

    /// Removes sets that were never checked off and exercises left without sets.
    /// With `autoComplete`, sets with reps entered are kept and marked complete instead.
    static func cleanUp(_ workout: Workout, autoComplete: Bool, context: ModelContext) {
        for entry in workout.orderedExercises {
            if autoComplete {
                for item in entry.allSets where !item.isCompleted && item.reps > 0 {
                    item.isCompleted = true
                    item.completedAt = item.completedAt ?? workout.startedAt
                }
            }
            let unfinished = entry.allSets.filter { !$0.isCompleted }
            if !unfinished.isEmpty {
                delete(unfinished, from: entry, context: context)
            }
            if entry.allSets.isEmpty {
                remove(entry, from: workout, context: context)
            }
        }
    }

    // MARK: Routines

    /// Saves the exercises of a workout as a new routine.
    @discardableResult
    static func makeRoutine(from workout: Workout, name: String, context: ModelContext) -> Routine {
        let count = (try? context.fetchCount(FetchDescriptor<Routine>())) ?? 0
        let routine = Routine(name: name, order: count)
        context.insert(routine)
        var items: [RoutineItem] = []
        for (index, entry) in workout.orderedExercises.enumerated() {
            guard let exercise = entry.exercise else { continue }
            let item = RoutineItem(order: index, targetSets: max(1, entry.completedWorkingSets.count))
            context.insert(item)
            item.exercise = exercise
            item.supersetGroup = entry.supersetGroup
            items.append(item)
        }
        routine.items = items
        context.saveReportingErrors()
        return routine
    }
}

/// Warm-up ramp: a few progressively heavier, low-rep sets before the working weight.
enum WarmupPlanner {
    struct WarmupSet: Equatable {
        let weight: Double
        let reps: Int
    }

    /// All values in the display unit. Weights are rounded down to the step; sets that
    /// round to the same weight, to the bar or below, or to the working weight are dropped.
    static func plan(working: Double, step: Double, bar: Double?, isCompound: Bool) -> [WarmupSet] {
        guard working > 0, step > 0 else { return [] }
        let ramp: [(Double, Int)] = isCompound ? [(0.4, 8), (0.6, 5), (0.8, 3)] : [(0.5, 10), (0.75, 5)]
        var result: [WarmupSet] = []
        if let bar, working >= bar * 1.5 {
            result.append(WarmupSet(weight: bar, reps: 10))
        }
        for (fraction, reps) in ramp {
            var weight = ((working * fraction) / step).rounded(.down) * step
            if let bar { weight = max(weight, bar) }
            guard weight > 0, weight < working - 0.001 else { continue }
            if let previous = result.last, weight <= previous.weight + 0.001 { continue }
            result.append(WarmupSet(weight: weight, reps: reps))
        }
        return result
    }
}
