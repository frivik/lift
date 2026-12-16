import Foundation

/// Routines rotate in their list order: after the last routine you trained comes the next one.
enum RoutineRotation {
    /// The routine to do next, given routines in order and finished workouts (any order).
    static func next(routines: [Routine], workouts: [Workout]) -> Routine? {
        guard !routines.isEmpty else { return nil }
        let ids = routines.map(\.persistentModelID)
        let last = workouts
            .filter { $0.endedAt != nil && $0.routine != nil }
            .max { $0.startedAt < $1.startedAt }
        guard let lastRoutine = last?.routine, let index = ids.firstIndex(of: lastRoutine.persistentModelID) else {
            return routines.first
        }
        return routines[(index + 1) % routines.count]
    }
}
