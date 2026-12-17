import Foundation

struct SetSuggestion {
    var weightKg: Double?
    var reps: Int?
}

/// The numbers suggested for each set of an exercise in a workout. Used by the set table
/// on the phone and by the Apple Watch, so both show the same targets.
enum SetSuggestions {
    /// Position of a set among the working (non-warm-up) sets.
    static func workingIndex(of index: Int, in sets: [SetEntry]) -> Int {
        sets[..<index].filter { !$0.isWarmup }.count
    }

    /// The recommendation for this set, adjusted to what was done on the last working set
    /// checked off this session: its weight if it differs, and its reps if it fell short
    /// (fatigue carries over, so the next set rarely beats the one before). With no
    /// recommendation at all, the last set is repeated.
    static func suggestion(for index: Int, in sets: [SetEntry], history: ExerciseHistoryContext?, loadType: LoadType) -> SetSuggestion {
        guard sets.indices.contains(index), !sets[index].isWarmup else { return SetSuggestion() }
        let previous = history?.lastSets[safe: workingIndex(of: index, in: sets)]
        if let plan = history, plan.recommendation.kind == .hold,
           plan.recommendation.targetWeightKg == nil, let previous {
            return SetSuggestion(weightKg: previous.weightKg, reps: previous.reps)
        }
        var weight = history?.recommendation.targetWeightKg ?? previous?.weightKg
        var reps = history?.recommendation.suggestedReps(previous: previous?.reps)
        if let earlier = sets[..<index].last(where: { !$0.isWarmup && $0.isCompleted }) {
            if earlier.weightKg > 0 || loadType == .assisted {
                weight = earlier.weightKg
            }
            if earlier.reps > 0, earlier.reps < (reps ?? .max) {
                reps = earlier.reps
            }
        }
        return SetSuggestion(weightKg: weight, reps: reps)
    }

    /// The weight of the first working set: entered, or else the suggestion.
    static func workingWeightKg(in sets: [SetEntry], history: ExerciseHistoryContext?, loadType: LoadType) -> Double? {
        guard let index = sets.firstIndex(where: { !$0.isWarmup }) else { return nil }
        if sets[index].weightKg > 0 { return sets[index].weightKg }
        if let weight = suggestion(for: index, in: sets, history: history, loadType: loadType).weightKg, weight > 0 { return weight }
        return nil
    }

    /// Set label: "1", "2"… for working sets, the warm-up letter for warm-ups.
    static func label(for index: Int, in sets: [SetEntry]) -> String {
        sets[index].isWarmup ? Fmt.warmupLetter : "\(workingIndex(of: index, in: sets) + 1)"
    }

    /// The same set last session, e.g. "60 × 10".
    static func previousText(for index: Int, in sets: [SetEntry], history: ExerciseHistoryContext?, unit: WeightUnit) -> String? {
        guard !sets[index].isWarmup,
              let snapshot = history?.lastSets[safe: workingIndex(of: index, in: sets)] else { return nil }
        return Fmt.set(snapshot, unit)
    }
}

extension Workout {
    /// The set to do now: the first unchecked set, with supersets alternating
    /// (the same order the Apple Watch uses).
    var currentSet: SetEntry? {
        let entries = orderedExercises
        let sets = entries.map(\.orderedSets)
        guard let position = SetOrder.next(groups: entries.map(\.supersetGroup), completed: sets.map { $0.map(\.isCompleted) }) else {
            return nil
        }
        return sets[position.exercise][position.set]
    }
}

extension Workout {
    /// "A", "B"… for an exercise in a superset (a group of two or more), in workout order.
    func supersetLetter(of entry: WorkoutExercise) -> String? {
        guard let group = entry.supersetGroup else { return nil }
        let entries = orderedExercises
        var groups: [Int] = []
        for item in entries {
            guard let value = item.supersetGroup, !groups.contains(value),
                  entries.filter({ $0.supersetGroup == value }).count > 1 else { continue }
            groups.append(value)
        }
        guard let index = groups.firstIndex(of: group) else { return nil }
        return String(UnicodeScalar(UInt8(65 + index % 26)))
    }
}
