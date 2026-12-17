import Foundation

struct WeekBucket: Identifiable {
    let start: Date
    var volumeKg: Double = 0
    var workouts: Int = 0
    var sets: Int = 0

    var id: Date { start }
}

struct PRRecord: Identifiable {
    let id = UUID()
    let exerciseName: String
    let date: Date
    let set: SetSnapshot
    let e1RM: Double
}

enum TrainingAnalytics {
    private static var calendar: Calendar { Calendar.current }

    /// Hard (working) sets per muscle over the last `days` days.
    /// Primary muscle = 1 set; each secondary muscle = ½ set (fractional counting).
    static func weeklyHardSets(_ workouts: [Workout], days: Int = 7, now: Date = .now) -> [Muscle: Double] {
        let start = calendar.date(byAdding: .day, value: -days, to: now) ?? now
        var result: [Muscle: Double] = [:]
        for workout in workouts where workout.endedAt != nil && workout.startedAt > start && workout.startedAt <= now {
            for entry in workout.allExercises {
                guard let exercise = entry.exercise else { continue }
                let count = Double(entry.completedWorkingSets.count)
                guard count > 0 else { continue }
                result[exercise.muscle, default: 0] += count
                for muscle in exercise.secondary where muscle != exercise.muscle {
                    result[muscle, default: 0] += count * 0.5
                }
            }
        }
        return result
    }

    static func weekStart(for date: Date) -> Date {
        calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? calendar.startOfDay(for: date)
    }

    /// One bucket per calendar week, oldest first, including empty weeks.
    static func weeklyBuckets(_ workouts: [Workout], weeks: Int = 12, now: Date = .now) -> [WeekBucket] {
        let thisWeek = weekStart(for: now)
        var order: [Date] = []
        var buckets: [Date: WeekBucket] = [:]
        for offset in stride(from: weeks - 1, through: 0, by: -1) {
            guard let date = calendar.date(byAdding: .weekOfYear, value: -offset, to: thisWeek) else { continue }
            let start = weekStart(for: date)
            if buckets[start] == nil {
                order.append(start)
                buckets[start] = WeekBucket(start: start)
            }
        }
        for workout in workouts where workout.endedAt != nil {
            let start = weekStart(for: workout.startedAt)
            guard var bucket = buckets[start] else { continue }
            bucket.volumeKg += workout.volumeKg
            bucket.workouts += 1
            bucket.sets += workout.completedWorkingSets.count
            buckets[start] = bucket
        }
        return order.compactMap { buckets[$0] }
    }

    /// Consecutive calendar weeks with at least one workout. The current week only
    /// counts once trained, but an untrained current week doesn't break the streak.
    static func weekStreak(_ workouts: [Workout], now: Date = .now) -> Int {
        let trainedWeeks = Set(workouts.filter { $0.endedAt != nil }.map { weekStart(for: $0.startedAt) })
        var cursor = weekStart(for: now)
        if !trainedWeeks.contains(cursor) {
            guard let previous = calendar.date(byAdding: .weekOfYear, value: -1, to: cursor) else { return 0 }
            cursor = weekStart(for: previous)
        }
        var streak = 0
        while trainedWeeks.contains(cursor) {
            streak += 1
            guard let previous = calendar.date(byAdding: .weekOfYear, value: -1, to: cursor) else { break }
            cursor = weekStart(for: previous)
        }
        return streak
    }

    /// Sessions whose best estimated 1RM beat every earlier session of the same exercise.
    static func recentPRs(_ exercises: [Exercise], since: Date) -> [PRRecord] {
        var records: [PRRecord] = []
        for exercise in exercises where !exercise.allEntries.isEmpty {
            var best = 0.0
            for session in ProgressionEngine.sessions(for: exercise) {
                let value = session.bestE1RM
                guard value > best + 0.01 else { continue }
                if best > 0, session.date >= since, let set = session.bestSet {
                    records.append(PRRecord(exerciseName: exercise.displayName, date: session.date, set: set, e1RM: value))
                }
                best = value
            }
        }
        return records.sorted { $0.date > $1.date }
    }
}
