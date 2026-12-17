import Foundation
import SwiftData

// The store is kept compatible with iCloud (CloudKit) sync, which requires:
// every attribute optional or with a default value, every relationship optional
// with an inverse, and no unique constraints. To-many relationships are therefore
// optional arrays; use the non-optional `all…` accessors in app code.

// MARK: - Exercise

@Model
final class Exercise {
    /// Stable identifier: a slug for built-in exercises, "custom-<uuid>" for user-created ones.
    /// Not marked unique (CloudKit can't enforce that); `ExerciseSeeder` merges duplicates.
    var key: String = ""
    var name: String = ""
    var muscleRaw: String = Muscle.chest.rawValue
    var secondaryRaw: [String] = []
    var equipmentRaw: String = Equipment.other.rawValue
    var mechanicRaw: String = Mechanic.compound.rawValue
    var isCustom: Bool = false
    var isFavorite: Bool = false
    var notes: String = ""
    var repMinOverride: Int?
    var repMaxOverride: Int?
    /// `LoadType` raw value. Empty until set; then derived from the equipment.
    var loadTypeRaw: String = ""
    /// Share of body weight moved by bodyweight and assisted exercises (0…1.2).
    /// `nil` = default for the load type. 0 = body weight is not counted.
    var bodyweightFactor: Double?
    /// Per-exercise weight step, in kg. `nil` = the default for the equipment (Settings).
    var weightStepKg: Double?
    var restOverride: Int?

    @Relationship(deleteRule: .cascade, inverse: \WorkoutExercise.exercise)
    var entries: [WorkoutExercise]? = []

    @Relationship(deleteRule: .nullify, inverse: \RoutineItem.exercise)
    var routineItems: [RoutineItem]? = []

    init(key: String, name: String, muscle: Muscle, secondary: [Muscle], equipment: Equipment, mechanic: Mechanic, isCustom: Bool) {
        self.key = key
        self.name = name
        self.muscleRaw = muscle.rawValue
        self.secondaryRaw = secondary.map(\.rawValue)
        self.equipmentRaw = equipment.rawValue
        self.mechanicRaw = mechanic.rawValue
        self.isCustom = isCustom
    }

    var allEntries: [WorkoutExercise] { entries ?? [] }

    var muscle: Muscle {
        get { Muscle(rawValue: muscleRaw) ?? .chest }
        set { muscleRaw = newValue.rawValue }
    }

    var secondary: [Muscle] {
        get { secondaryRaw.compactMap { Muscle(rawValue: $0) } }
        set { secondaryRaw = newValue.map(\.rawValue) }
    }

    var equipment: Equipment {
        get { Equipment(rawValue: equipmentRaw) ?? .other }
        set { equipmentRaw = newValue.rawValue }
    }

    var mechanic: Mechanic {
        get { Mechanic(rawValue: mechanicRaw) ?? .compound }
        set { mechanicRaw = newValue.rawValue }
    }

    var loadType: LoadType {
        get { LoadType(rawValue: loadTypeRaw) ?? (equipment == .bodyweight ? .bodyweight : .weight) }
        set { loadTypeRaw = newValue.rawValue }
    }

    /// Share of body weight that counts toward the load (0 for weighted exercises).
    var bodyweightShare: Double {
        guard loadType != .weight else { return 0 }
        return min(max(bodyweightFactor ?? 1, 0), 1.2)
    }

    var subtitle: String { "\(muscle.name) · \(equipment.name)" }

    /// The name to show. Built-in exercises are stored with their English name (which stays
    /// the stable lookup key) and shown in the user's language; custom ones as typed.
    var displayName: String { isCustom ? name : ExerciseNames.localized(name) }

    /// True when the name or the shown name contains `search`.
    func matches(_ search: String) -> Bool {
        search.isEmpty || displayName.localizedStandardContains(search) || name.localizedStandardContains(search)
    }

    var pattern: MovementPattern { MovementPattern.classify(self) }

    /// The rep range used for progression: the user's override, or the default for this exercise type.
    var repRange: ClosedRange<Int> {
        if let low = repMinOverride, let high = repMaxOverride, low >= 1, high >= low {
            return low...high
        }
        return TrainingSettings.current.defaultRepRange(for: self)
    }

    /// The load actually moved: the weight for weighted exercises, body weight × share
    /// plus added weight for bodyweight exercises, and body weight × share minus the
    /// assistance for assisted ones. Without a known body weight only the entered
    /// weight counts (and assisted sets count as 0).
    func effectiveLoadKg(entered: Double, bodyWeightKg: Double?) -> Double {
        switch loadType {
        case .weight:
            return entered
        case .bodyweight:
            return (bodyWeightKg ?? 0) * bodyweightShare + entered
        case .assisted:
            guard let bodyWeightKg, bodyweightShare > 0 else { return 0 }
            return max(0, bodyWeightKg * bodyweightShare - entered)
        }
    }

    var lastPerformed: Date? {
        allEntries.compactMap { entry -> Date? in
            guard let workout = entry.workout, workout.endedAt != nil, !entry.completedWorkingSets.isEmpty else { return nil }
            return workout.startedAt
        }
        .max()
    }
}

// MARK: - Workout

@Model
final class Workout {
    var name: String = ""
    var startedAt: Date = Date.now
    /// `nil` while the workout is in progress.
    var endedAt: Date?
    var notes: String = ""
    /// True once the workout has been written to Apple Health.
    var savedToHealth: Bool = false
    /// The routine this workout was started from, if any.
    var routine: Routine?

    @Relationship(deleteRule: .cascade, inverse: \WorkoutExercise.workout)
    var exercises: [WorkoutExercise]? = []

    init(name: String, startedAt: Date = .now) {
        self.name = name
        self.startedAt = startedAt
    }

    var allExercises: [WorkoutExercise] { exercises ?? [] }
    var orderedExercises: [WorkoutExercise] { allExercises.sorted { $0.order < $1.order } }
    var isActive: Bool { endedAt == nil }
    var duration: TimeInterval { max(0, (endedAt ?? .now).timeIntervalSince(startedAt)) }
    var completedWorkingSets: [SetEntry] { allExercises.flatMap(\.completedWorkingSets) }
    /// Sum of load × reps over completed working sets (bodyweight included where known).
    var volumeKg: Double { completedWorkingSets.reduce(0) { $0 + $1.effectiveLoadKg * Double($1.reps) } }

    static func defaultName(for date: Date = .now) -> String {
        switch Calendar.current.component(.hour, from: date) {
        case 5..<12: String(localized: "Morning Workout")
        case 12..<17: String(localized: "Afternoon Workout")
        case 17..<22: String(localized: "Evening Workout")
        default: String(localized: "Night Workout")
        }
    }
}

// MARK: - WorkoutExercise

@Model
final class WorkoutExercise {
    var order: Int = 0
    /// Notes for this exercise in this session (e.g. seat height, how it felt).
    var notes: String = ""
    /// Exercises sharing a group number are done as a superset.
    var supersetGroup: Int?
    var workout: Workout?
    var exercise: Exercise?

    @Relationship(deleteRule: .cascade, inverse: \SetEntry.workoutExercise)
    var sets: [SetEntry]? = []

    init(order: Int) {
        self.order = order
    }

    var allSets: [SetEntry] { sets ?? [] }
    var orderedSets: [SetEntry] { allSets.sorted { $0.order < $1.order } }
    var completedWorkingSets: [SetEntry] { orderedSets.filter { $0.isCompleted && !$0.isWarmup } }
}

// MARK: - SetEntry

@Model
final class SetEntry {
    var order: Int = 0
    /// The number entered, always stored in kilograms. For bodyweight exercises this is
    /// the added weight; for assisted exercises it is the assistance.
    var weightKg: Double = 0
    // A deliberate zero must not be replaced by a previous weight suggestion.
    var enteredZeroWeight: Bool = false
    var hasEnteredWeight: Bool { weightKg > 0 || enteredZeroWeight }
    var reps: Int = 0
    /// Reps in reserve (0 = failure). `nil` when not recorded.
    var rir: Int?
    var isWarmup: Bool = false
    var isCompleted: Bool = false
    var completedAt: Date?
    /// Body weight when the set was logged (bodyweight and assisted exercises only).
    var bodyWeightKg: Double?
    var workoutExercise: WorkoutExercise?

    init(order: Int, weightKg: Double = 0, reps: Int = 0, isWarmup: Bool = false) {
        self.order = order
        self.weightKg = weightKg
        self.reps = reps
        self.rir = nil
        self.isWarmup = isWarmup
        self.isCompleted = false
        self.completedAt = nil
    }

    var exercise: Exercise? { workoutExercise?.exercise }

    /// The load actually moved, using the body weight logged with the set,
    /// or the current body weight for older sets.
    var effectiveLoadKg: Double {
        guard let exercise else { return weightKg }
        return exercise.effectiveLoadKg(entered: weightKg, bodyWeightKg: bodyWeightKg ?? BodyWeightStore.currentKg)
    }

    var estimatedOneRepMax: Double { OneRepMax.estimate(weight: effectiveLoadKg, reps: reps) }
}

// MARK: - Routines

/// A saved workout plan. Routines rotate in order: after Push comes Pull, and so on.
@Model
final class Routine {
    var name: String = ""
    var order: Int = 0
    var createdAt: Date = Date.now
    var notes: String = ""

    @Relationship(deleteRule: .cascade, inverse: \RoutineItem.routine)
    var items: [RoutineItem]? = []

    @Relationship(deleteRule: .nullify, inverse: \Workout.routine)
    var workouts: [Workout]? = []

    init(name: String, order: Int) {
        self.name = name
        self.order = order
    }

    var orderedItems: [RoutineItem] { (items ?? []).sorted { $0.order < $1.order } }

    var lastPerformed: Date? {
        (workouts ?? []).filter { $0.endedAt != nil }.map(\.startedAt).max()
    }
}

@Model
final class RoutineItem {
    var order: Int = 0
    var targetSets: Int = 3
    var supersetGroup: Int?
    var routine: Routine?
    var exercise: Exercise?

    init(order: Int, targetSets: Int) {
        self.order = order
        self.targetSets = targetSets
    }
}

// MARK: - Body weight

@Model
final class BodyWeightEntry {
    var date: Date = Date.now
    var weightKg: Double = 0
    /// "manual" or "health".
    var source: String = "manual"

    init(date: Date = .now, weightKg: Double, source: String = "manual") {
        self.date = date
        self.weightKg = weightKg
        self.source = source
    }
}

enum FrivikLiftSchema {
    static let models: [any PersistentModel.Type] = [
        Exercise.self, Workout.self, WorkoutExercise.self, SetEntry.self,
        Routine.self, RoutineItem.self, BodyWeightEntry.self,
    ]
}

// MARK: - Localized exercise names

enum ExerciseNames {
    /// Looks up a built-in exercise name in the "Exercises" string table; unknown names
    /// (e.g. a renamed built-in exercise) are returned unchanged.
    static func localized(_ englishName: String) -> String {
        Bundle.main.localizedString(forKey: englishName, value: englishName, table: "Exercises")
    }
}
