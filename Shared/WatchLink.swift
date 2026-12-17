import Foundation

// The iPhone app owns the logbook. The Apple Watch app is a remote control for the workout
// in progress, plus the heart-rate sensor. They talk through WatchConnectivity with these
// plain Codable values, sent as JSON `Data` under the keys in `WatchLink`.
//
// Phone → watch: `WatchState`, the whole picture of the active workout (small: one workout).
// Watch → phone: `WatchCommand`s (numbered, so the watch can show them at once and drop them
// when the phone confirms) and `WatchMetrics` (heart rate and calories, every few seconds).

enum WatchLink {
    static let stateKey = "state"
    static let commandKey = "command"
    static let metricsKey = "metrics"

    static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        return encoder
    }()

    static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return decoder
    }()

    static let kgPerLb = 0.45359237
}

// MARK: - Phone → watch

struct WatchState: Codable, Equatable {
    var sentAt: Date
    /// High-water mark for numbering. Delivery can be out of order.
    var ackSeq: Int
    /// "kg" or "lb".
    var unit: String
    /// Start the rest timer automatically after each set (a phone setting).
    var autoRest: Bool
    var workout: WatchWorkout?
    var routines: [WatchRoutine]
    /// The workout that ended most recently, so the watch can save or discard its Health workout.
    var ended: WatchEnded?

    var acknowledged: [Int]? = nil

    func confirms(_ sequence: Int) -> Bool {
        acknowledged?.contains(sequence) ?? (sequence <= ackSeq)
    }

    var isPounds: Bool { unit == "lb" }

    /// Equal apart from the send time (used to skip sending the same state twice).
    func sameContent(as other: WatchState) -> Bool {
        var copy = other
        copy.sentAt = sentAt
        return copy == self
    }
}

struct WatchRoutine: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    var isNext: Bool
    var exerciseCount: Int
}

struct WatchEnded: Codable, Equatable {
    var workoutID: String
    /// False when the workout was discarded (or finished with no sets checked off).
    var kept: Bool
    var endedAt: Date
}

struct WatchWorkout: Codable, Equatable {
    var id: String
    var name: String
    var startedAt: Date
    var exercises: [WatchExercise]
    var restStartedAt: Date?
    var restEndsAt: Date?
    var restSetID: String? = nil

    var completedWorkingSets: Int {
        exercises.reduce(0) { $0 + $1.sets.filter { $0.isCompleted && !$0.isWarmup }.count }
    }

    var hasCompletedSets: Bool { exercises.contains { $0.sets.contains(where: \.isCompleted) } }

    func isResting(at date: Date = .now) -> Bool {
        guard let restEndsAt else { return false }
        return restEndsAt > date
    }
}

struct WatchExercise: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    /// Unit label for the number entered: "kg", "+kg" (added weight) or "−kg" (assistance).
    var loadLabel: String
    /// True for bodyweight and assisted exercises, where 0 is a valid number.
    var allowsZeroWeight: Bool
    /// The recommendation, e.g. "Increase weight" and "62.5 kg × 6–10 reps · 3 sets".
    var advice: String?
    var adviceDetail: String?
    /// Weight step for the Digital Crown, in kg.
    var stepKg: Double
    /// Superset letter ("A") if this exercise is part of one.
    var supersetLetter: String?
    var restSeconds: Int
    /// False in the middle of a superset: go straight on to the next exercise.
    var restsAfter: Bool
    var sets: [WatchSet]
    var smartRest: Bool? = nil
}

struct WatchSet: Codable, Equatable, Identifiable {
    var id: String
    /// "1", "2"… or the warm-up letter.
    var label: String
    var isWarmup: Bool
    var isCompleted: Bool
    /// What was entered, or else the suggestion, in kg.
    var weightKg: Double
    var reps: Int
    var rir: Int?
    /// Same set last session, e.g. "60 × 10".
    var previous: String?
}

// MARK: - Watch → phone

struct WatchCommand: Codable, Equatable {
    enum Kind: Codable, Equatable {
        case completeSet(setID: String, weightKg: Double, reps: Int)
        case uncompleteSet(setID: String)
        case setRIR(setID: String, rir: Int?)
        case addSet(exerciseID: String)
        case adjustRest(seconds: Int)
        case skipRest
        /// `routineID` nil = an empty workout.
        case startWorkout(routineID: String?)
        case finishWorkout
        case requestState
    }

    var seq: Int
    var kind: Kind
    var workoutID: String? = nil
}

/// Live values from the watch's workout session. Sent only while the phone is reachable.
struct WatchMetrics: Codable, Equatable {
    /// The workout the watch session belongs to.
    var workoutID: String?
    var isTracking: Bool
    var heartRate: Double?
    var activeKcal: Double?
    var sentAt: Date
}

// MARK: - Shared workout logic

/// Where the user is in a workout.
struct WatchPosition: Equatable {
    var exerciseIndex: Int
    var setIndex: Int
}

extension WatchWorkout {
    /// The next set to do. Exercises in a superset alternate set by set
    /// (A1 set 1, A2 set 1, A1 set 2…); other exercises are done one after the other.
    func nextPosition() -> WatchPosition? {
        SetOrder.next(groups: exercises.map(\.supersetLetter), completed: exercises.map { $0.sets.map(\.isCompleted) })
            .map { WatchPosition(exerciseIndex: $0.exercise, setIndex: $0.set) }
    }

    func position(ofSet setID: String) -> WatchPosition? {
        for (exerciseIndex, exercise) in exercises.enumerated() {
            if let setIndex = exercise.sets.firstIndex(where: { $0.id == setID }) {
                return WatchPosition(exerciseIndex: exerciseIndex, setIndex: setIndex)
            }
        }
        return nil
    }

    /// The workout as it will be once the phone has handled `kind`. Lets the watch show a
    /// change at once; the phone's next state replaces it.
    func applying(_ kind: WatchCommand.Kind, autoRest: Bool, now: Date = .now) -> WatchWorkout {
        var copy = self
        switch kind {
        case let .completeSet(setID, weightKg, reps):
            guard let position = position(ofSet: setID) else { break }
            copy.exercises[position.exerciseIndex].sets[position.setIndex].isCompleted = true
            copy.exercises[position.exerciseIndex].sets[position.setIndex].weightKg = weightKg
            copy.exercises[position.exerciseIndex].sets[position.setIndex].reps = reps
            let exercise = copy.exercises[position.exerciseIndex]
            let set = exercise.sets[position.setIndex]
            if autoRest && (set.isWarmup || exercise.restsAfter) {
                copy.restStartedAt = now
                copy.restSetID = setID
                let seconds = RestDuration.seconds(base: exercise.restSeconds, smart: exercise.smartRest == true,
                                                  rir: set.rir, warmup: set.isWarmup)
                copy.restEndsAt = now.addingTimeInterval(TimeInterval(seconds))
            } else if autoRest {
                copy.restStartedAt = nil
                copy.restEndsAt = nil
            }
        case let .uncompleteSet(setID):
            guard let position = position(ofSet: setID) else { break }
            copy.exercises[position.exerciseIndex].sets[position.setIndex].isCompleted = false
            if restSetID == setID { copy.restStartedAt = nil; copy.restEndsAt = nil; copy.restSetID = nil }
        case let .setRIR(setID, rir):
            guard let position = position(ofSet: setID) else { break }
            let exercise = exercises[position.exerciseIndex]
            let set = exercise.sets[position.setIndex]
            if restSetID == setID, let end = restEndsAt, end > now, exercise.smartRest == true, !set.isWarmup {
                let old = RestDuration.seconds(base: exercise.restSeconds, smart: true, rir: set.rir)
                let new = RestDuration.seconds(base: exercise.restSeconds, smart: true, rir: rir)
                copy.restEndsAt = end.addingTimeInterval(TimeInterval(new - old))
            }
            copy.exercises[position.exerciseIndex].sets[position.setIndex].rir = rir
        case let .addSet(exerciseID):
            guard let index = exercises.firstIndex(where: { $0.id == exerciseID }) else { break }
            let sets = exercises[index].sets
            let template = sets.last(where: { !$0.isWarmup })
            let working = sets.filter { !$0.isWarmup }.count
            copy.exercises[index].sets.append(WatchSet(
                id: "pending-\(exerciseID)-\(sets.count)",
                label: "\(working + 1)",
                isWarmup: false,
                isCompleted: false,
                weightKg: template?.weightKg ?? 0,
                reps: template?.reps ?? 0,
                rir: nil,
                previous: nil
            ))
        case let .adjustRest(seconds):
            guard let end = restEndsAt else { break }
            let newEnd = end.addingTimeInterval(TimeInterval(seconds))
            if newEnd.timeIntervalSince(now) > 1 {
                copy.restEndsAt = newEnd
            } else {
                copy.restStartedAt = nil
                copy.restEndsAt = nil
            }
        case .skipRest:
            copy.restStartedAt = nil
            copy.restEndsAt = nil
        case .startWorkout, .finishWorkout, .requestState:
            break
        }
        return copy
    }
}

/// The order sets are done in, shared by the phone and the watch. Exercises in a superset
/// (neighbours with the same group) alternate set by set (A1 set 1, A2 set 1, A1 set 2…);
/// other exercises are done one after the other.
enum SetOrder {
    static func next<Group: Equatable>(groups: [Group?], completed: [[Bool]]) -> (exercise: Int, set: Int)? {
        var index = 0
        while index < completed.count {
            var end = index + 1
            if let group = groups[index] {
                while end < completed.count, groups[end] == group { end += 1 }
            }
            let rounds = completed[index..<end].map(\.count).max() ?? 0
            for round in 0..<rounds {
                for member in index..<end where completed[member].indices.contains(round) && !completed[member][round] {
                    return (member, round)
                }
            }
            index = end
        }
        return nil
    }
}

/// Shared by the phone timer and the watch's local preview while commands are in flight.
enum RestDuration {
    static func seconds(base: Int, smart: Bool, rir: Int?, warmup: Bool = false) -> Int {
        if warmup { return 60 }
        let adjustment = smart ? rir.map { (2 - min(4, max(0, $0))) * 15 } ?? 0 : 0
        return min(600, max(30, base + adjustment))
    }
}
