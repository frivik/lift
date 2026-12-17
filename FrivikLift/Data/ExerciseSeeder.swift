import Foundation
import SwiftData

enum ExerciseSeeder {
    /// Inserts any built-in exercises that are missing, fills in fields added in later
    /// versions, and merges duplicates (which iCloud sync can create when two devices
    /// seed the same exercise). Safe to run on every launch.
    @MainActor
    static func seed(into context: ModelContext) {
        var existing = (try? context.fetch(FetchDescriptor<Exercise>())) ?? []
        var changed = mergeDuplicates(&existing, context: context)

        let catalog = Dictionary(ExerciseCatalog.all.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
        var keys = Set<String>()
        for exercise in existing {
            keys.insert(exercise.key)
            // Exercises created before load types existed.
            if exercise.loadTypeRaw.isEmpty {
                if let item = catalog[exercise.key] {
                    exercise.loadType = item.resolvedLoadType
                    exercise.bodyweightFactor = item.bodyweightFactor
                } else {
                    exercise.loadType = exercise.equipment == .bodyweight ? .bodyweight : .weight
                }
                changed = true
            }
        }

        for item in ExerciseCatalog.all where !keys.contains(item.key) {
            let exercise = Exercise(
                key: item.key,
                name: item.name,
                muscle: item.muscle,
                secondary: item.secondary,
                equipment: item.equipment,
                mechanic: item.mechanic,
                isCustom: false
            )
            exercise.loadType = item.resolvedLoadType
            exercise.bodyweightFactor = item.bodyweightFactor
            context.insert(exercise)
            keys.insert(item.key)
            changed = true
        }
        if changed {
            context.saveReportingErrors()
        }
    }

    /// Keeps one exercise per key (the one with the most history) and moves the
    /// logged sessions and routine items of the others onto it.
    @MainActor
    private static func mergeDuplicates(_ exercises: inout [Exercise], context: ModelContext) -> Bool {
        let groups = Dictionary(grouping: exercises, by: \.key).filter { $0.value.count > 1 }
        guard !groups.isEmpty else { return false }
        var doomed = Set<PersistentIdentifier>()
        for (_, group) in groups {
            let sorted = group.sorted { $0.allEntries.count > $1.allEntries.count }
            let keeper = sorted[0]
            for duplicate in sorted.dropFirst() {
                for entry in duplicate.allEntries {
                    entry.exercise = keeper
                }
                for item in duplicate.routineItems ?? [] {
                    item.exercise = keeper
                }
                // Detach before deleting so the cascade rule can't take the moved sessions along.
                duplicate.entries = []
                duplicate.routineItems = []
                keeper.isFavorite = keeper.isFavorite || duplicate.isFavorite
                if keeper.notes.isEmpty { keeper.notes = duplicate.notes }
                doomed.insert(duplicate.persistentModelID)
                context.delete(duplicate)
            }
        }
        exercises.removeAll { doomed.contains($0.persistentModelID) }
        return true
    }
}
