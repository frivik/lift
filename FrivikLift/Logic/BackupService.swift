import Foundation
import SwiftData
import UniformTypeIdentifiers

/// Full backup of everything in Frivik Lift as a JSON file, and restore from it.
/// Works without iCloud: save the file to Files, iCloud Drive or another device.
enum BackupService {
    static let currentVersion = 1

    struct Backup: Codable {
        var app = "Frivik Lift"
        var version = BackupService.currentVersion
        var exportedAt = Date.now
        var exercises: [ExerciseRecord]
        var workouts: [WorkoutRecord]
        var routines: [RoutineRecord]
        var bodyWeights: [BodyWeightRecord]
    }

    struct ExerciseRecord: Codable {
        var key: String
        var name: String
        var muscle: String
        var secondary: [String]
        var equipment: String
        var mechanic: String
        var isCustom: Bool
        var isFavorite: Bool
        var notes: String
        var repMin: Int?
        var repMax: Int?
        var loadType: String
        var bodyweightFactor: Double?
        var weightStepKg: Double?
        var restOverride: Int?
    }

    struct SetRecord: Codable {
        var order: Int
        var weightKg: Double
        var reps: Int
        var rir: Int?
        var isWarmup: Bool
        var isCompleted: Bool
        var completedAt: Date?
        var bodyWeightKg: Double?
    }

    struct WorkoutExerciseRecord: Codable {
        var exerciseKey: String
        var order: Int
        var notes: String
        var supersetGroup: Int?
        var sets: [SetRecord]
    }

    struct WorkoutRecord: Codable {
        var name: String
        var startedAt: Date
        var endedAt: Date?
        var notes: String
        var savedToHealth: Bool
        var routineIndex: Int?
        var exercises: [WorkoutExerciseRecord]
    }

    struct RoutineItemRecord: Codable {
        var exerciseKey: String
        var order: Int
        var targetSets: Int
        var supersetGroup: Int?
    }

    struct RoutineRecord: Codable {
        var name: String
        var order: Int
        var notes: String
        var createdAt: Date
        var items: [RoutineItemRecord]
    }

    struct BodyWeightRecord: Codable {
        var date: Date
        var weightKg: Double
        var source: String
    }

    enum BackupError: LocalizedError {
        case notABackup
        case newerVersion(Int)

        var errorDescription: String? {
            switch self {
            case .notABackup: String(localized: "This file isn't a Frivik Lift backup.")
            case .newerVersion(let version): String(localized: "This backup was made by a newer version of Frivik Lift (format \(version)). Update the app, then try again.")
            }
        }
    }

    // MARK: Export

    @MainActor
    static func makeBackup(context: ModelContext) throws -> Backup {
        let exercises = try context.fetch(FetchDescriptor<Exercise>(sortBy: [SortDescriptor(\.name)]))
        let routines = try context.fetch(FetchDescriptor<Routine>(sortBy: [SortDescriptor(\.order)]))
        let workouts = try context.fetch(FetchDescriptor<Workout>(sortBy: [SortDescriptor(\.startedAt)]))
        let weights = try context.fetch(FetchDescriptor<BodyWeightEntry>(sortBy: [SortDescriptor(\.date)]))
        let routineIndex = Dictionary(routines.enumerated().map { ($1.persistentModelID, $0) }, uniquingKeysWith: { first, _ in first })

        return Backup(
            exercises: exercises.map { exercise in
                ExerciseRecord(
                    key: exercise.key, name: exercise.name, muscle: exercise.muscleRaw, secondary: exercise.secondaryRaw,
                    equipment: exercise.equipmentRaw, mechanic: exercise.mechanicRaw, isCustom: exercise.isCustom,
                    isFavorite: exercise.isFavorite, notes: exercise.notes, repMin: exercise.repMinOverride, repMax: exercise.repMaxOverride,
                    loadType: exercise.loadType.rawValue, bodyweightFactor: exercise.bodyweightFactor, weightStepKg: exercise.weightStepKg, restOverride: exercise.restOverride
                )
            },
            workouts: workouts.map { workout in
                WorkoutRecord(
                    name: workout.name, startedAt: workout.startedAt, endedAt: workout.endedAt, notes: workout.notes,
                    savedToHealth: workout.savedToHealth,
                    routineIndex: workout.routine.flatMap { routineIndex[$0.persistentModelID] },
                    exercises: workout.orderedExercises.compactMap { entry in
                        guard let key = entry.exercise?.key else { return nil }
                        return WorkoutExerciseRecord(
                            exerciseKey: key, order: entry.order, notes: entry.notes, supersetGroup: entry.supersetGroup,
                            sets: entry.orderedSets.map { item in
                                SetRecord(order: item.order, weightKg: item.weightKg, reps: item.reps, rir: item.rir,
                                          isWarmup: item.isWarmup, isCompleted: item.isCompleted, completedAt: item.completedAt,
                                          bodyWeightKg: item.bodyWeightKg)
                            }
                        )
                    }
                )
            },
            routines: routines.map { routine in
                RoutineRecord(
                    name: routine.name, order: routine.order, notes: routine.notes, createdAt: routine.createdAt,
                    items: routine.orderedItems.compactMap { item in
                        guard let key = item.exercise?.key else { return nil }
                        return RoutineItemRecord(exerciseKey: key, order: item.order, targetSets: item.targetSets, supersetGroup: item.supersetGroup)
                    }
                )
            },
            bodyWeights: weights.map { BodyWeightRecord(date: $0.date, weightKg: $0.weightKg, source: $0.source) }
        )
    }

    static func encode(_ backup: Backup) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(backup)
    }

    static func decode(_ data: Data) throws -> Backup {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let backup = try? decoder.decode(Backup.self, from: data), backup.app == "Frivik Lift" else {
            throw BackupError.notABackup
        }
        guard backup.version <= currentVersion else { throw BackupError.newerVersion(backup.version) }
        return backup
    }

    /// Writes a backup file to a temporary location for sharing.
    @MainActor
    static func writeBackup(context: ModelContext) throws -> URL {
        let data = try encode(makeBackup(context: context))
        let stamp = Date.now.formatted(.iso8601.year().month().day())
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Frivik-Lift-Backup-\(stamp).json")
        try data.write(to: url, options: .atomic)
        return url
    }

    // MARK: Restore

    struct RestoreSummary {
        let workouts: Int
        let routines: Int
        let bodyWeights: Int
    }

    /// Replaces all workouts, routines and body weights with the backup's, and updates
    /// exercises (matched by key; custom exercises missing here are created).
    @MainActor
    static func restore(_ backup: Backup, context: ModelContext) throws -> RestoreSummary {
        for workout in try context.fetch(FetchDescriptor<Workout>()) { context.delete(workout) }
        for routine in try context.fetch(FetchDescriptor<Routine>()) { context.delete(routine) }
        for entry in try context.fetch(FetchDescriptor<BodyWeightEntry>()) { context.delete(entry) }
        try context.save()

        var byKey = Dictionary(try context.fetch(FetchDescriptor<Exercise>()).map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
        for record in backup.exercises {
            let exercise: Exercise
            if let existing = byKey[record.key] {
                exercise = existing
            } else {
                exercise = Exercise(key: record.key, name: record.name, muscle: .chest, secondary: [], equipment: .other, mechanic: .compound, isCustom: record.isCustom)
                context.insert(exercise)
                byKey[record.key] = exercise
            }
            exercise.name = record.name
            exercise.muscleRaw = record.muscle
            exercise.secondaryRaw = record.secondary
            exercise.equipmentRaw = record.equipment
            exercise.mechanicRaw = record.mechanic
            exercise.isCustom = record.isCustom
            exercise.isFavorite = record.isFavorite
            exercise.notes = record.notes
            exercise.repMinOverride = record.repMin
            exercise.repMaxOverride = record.repMax
            exercise.loadTypeRaw = record.loadType
            exercise.bodyweightFactor = record.bodyweightFactor
            exercise.weightStepKg = record.weightStepKg
            exercise.restOverride = record.restOverride.map { min(600, max(30, $0)) }
        }

        var routines: [Routine] = []
        for record in backup.routines {
            let routine = Routine(name: record.name, order: record.order)
            context.insert(routine)
            routine.notes = record.notes
            routine.createdAt = record.createdAt
            var items: [RoutineItem] = []
            for itemRecord in record.items {
                guard let exercise = byKey[itemRecord.exerciseKey] else { continue }
                let item = RoutineItem(order: itemRecord.order, targetSets: itemRecord.targetSets)
                context.insert(item)
                item.exercise = exercise
                item.supersetGroup = itemRecord.supersetGroup
                items.append(item)
            }
            routine.items = items
            routines.append(routine)
        }

        for record in backup.workouts {
            let workout = Workout(name: record.name, startedAt: record.startedAt)
            context.insert(workout)
            workout.endedAt = record.endedAt
            workout.notes = record.notes
            workout.savedToHealth = record.savedToHealth
            if let index = record.routineIndex { workout.routine = routines[safe: index] }
            var entries: [WorkoutExercise] = []
            for entryRecord in record.exercises {
                guard let exercise = byKey[entryRecord.exerciseKey] else { continue }
                let entry = WorkoutExercise(order: entryRecord.order)
                context.insert(entry)
                entry.exercise = exercise
                entry.notes = entryRecord.notes
                entry.supersetGroup = entryRecord.supersetGroup
                var sets: [SetEntry] = []
                for setRecord in entryRecord.sets {
                    let item = SetEntry(order: setRecord.order, weightKg: setRecord.weightKg, reps: setRecord.reps, isWarmup: setRecord.isWarmup)
                    context.insert(item)
                    item.rir = setRecord.rir
                    item.isCompleted = setRecord.isCompleted
                    item.completedAt = setRecord.completedAt
                    item.bodyWeightKg = setRecord.bodyWeightKg
                    sets.append(item)
                }
                entry.sets = sets
                entries.append(entry)
            }
            workout.exercises = entries
        }

        for record in backup.bodyWeights {
            context.insert(BodyWeightEntry(date: record.date, weightKg: record.weightKg, source: record.source))
        }
        try context.save()
        BodyWeightStore.refresh(from: context)
        return RestoreSummary(workouts: backup.workouts.count, routines: backup.routines.count, bodyWeights: backup.bodyWeights.count)
    }
}
