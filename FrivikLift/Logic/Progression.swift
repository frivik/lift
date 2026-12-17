import SwiftUI
import SwiftData

// MARK: - Estimated one-rep max

enum OneRepMax {
    /// Epley (1985): 1RM ≈ weight × (1 + reps / 30).
    /// Most accurate for sets of roughly 10 reps or fewer; used here to compare sets across rep counts.
    static func estimate(weight: Double, reps: Int) -> Double {
        guard weight > 0, reps > 0 else { return 0 }
        return reps == 1 ? weight : weight * (1 + Double(reps) / 30)
    }
}

// MARK: - History snapshots

struct SetSnapshot: Hashable {
    /// The number entered (weight, added weight or assistance), in kg.
    let weightKg: Double
    let reps: Int
    let rir: Int?
    /// The load actually moved, in kg (see `Exercise.effectiveLoadKg`).
    let loadKg: Double
    let loadType: LoadType
    var recordedBodyWeightKg: Double? = nil

    init(weightKg: Double, reps: Int, rir: Int?, loadKg: Double? = nil, loadType: LoadType = .weight) {
        self.weightKg = weightKg
        self.reps = reps
        self.rir = rir
        self.loadKg = loadKg ?? weightKg
        self.loadType = loadType
    }

    init(_ set: SetEntry) {
        self.init(
            weightKg: set.weightKg,
            reps: set.reps,
            rir: set.rir,
            loadKg: set.effectiveLoadKg,
            loadType: set.exercise?.loadType ?? .weight
        )
        recordedBodyWeightKg = set.bodyWeightKg
    }

    var e1RM: Double { OneRepMax.estimate(weight: loadKg, reps: reps) }
}

/// The completed working sets of one exercise in one finished workout.
struct SessionSummary: Identifiable {
    let id: PersistentIdentifier
    let date: Date
    let sets: [SetSnapshot]
    var loadType: LoadType = .weight
    var notes: String = ""

    /// The hardest entered value: most weight, or least assistance.
    var topWeightKg: Double {
        let values = sets.map(\.weightKg)
        return (loadType == .assisted ? values.min() : values.max()) ?? 0
    }
    var topSets: [SetSnapshot] { sets.filter { abs($0.weightKg - topWeightKg) < 0.01 } }
    var topLoadKg: Double { sets.map(\.loadKg).max() ?? 0 }
    var bestE1RM: Double { sets.map(\.e1RM).max() ?? 0 }
    var volumeKg: Double { sets.reduce(0) { $0 + $1.loadKg * Double($1.reps) } }
    var totalReps: Int { sets.reduce(0) { $0 + $1.reps } }
    var maxReps: Int { sets.map(\.reps).max() ?? 0 }
    /// No load could be calculated (bodyweight without a body weight, band work…).
    var isUnloaded: Bool { topLoadKg <= 0 }

    /// The set with the best estimated 1RM (or the most reps when unloaded).
    var bestSet: SetSnapshot? {
        sets.max { lhs, rhs in
            lhs.e1RM == rhs.e1RM ? lhs.reps < rhs.reps : lhs.e1RM < rhs.e1RM
        }
    }
}

// MARK: - Recommendation

struct Recommendation {
    enum Kind {
        case start, increaseLoad, addReps, hold, reduceLoad, deload, addLoadBodyweight
    }

    let kind: Kind
    /// The number to enter for the working sets, in kg (weight, added weight or assistance).
    let targetWeightKg: Double?
    let repRange: ClosedRange<Int>
    let targetSets: Int
    var loadType: LoadType = .weight
    /// Reps to add per set when the advice is to add reps.
    var repStep: Int = 1
    let headline: String
    let reason: String

    var symbol: String {
        switch kind {
        case .start: "flag.checkered"
        case .increaseLoad, .addLoadBodyweight: "arrow.up.circle.fill"
        case .addReps: "plus.circle.fill"
        case .hold: "equal.circle.fill"
        case .reduceLoad, .deload: "arrow.down.circle.fill"
        }
    }

    var tint: Color {
        switch kind {
        case .start: .gray
        case .increaseLoad, .addLoadBodyweight: .green
        case .addReps: .blue
        case .hold: .orange
        case .reduceLoad, .deload: .purple
        }
    }

    /// Reps to suggest for a working set, given what was done in the same set last session.
    func suggestedReps(previous: Int?) -> Int {
        switch kind {
        case .addReps:
            let last = previous ?? repRange.lowerBound
            return min(max(last + repStep, repRange.lowerBound), repRange.upperBound)
        default:
            return repRange.lowerBound
        }
    }

    func summary(unit: WeightUnit) -> String {
        let reps = Fmt.reps(repRange)
        let sets = Fmt.sets(targetSets)
        if let weight = targetWeightKg {
            let value = Fmt.weight(weight, unit)
            switch loadType {
            case .weight where weight > 0:
                return String(localized: "\(value) × \(reps) reps · \(sets)", comment: "Target: weight × rep range · number of sets")
            case .bodyweight where weight > 0:
                return String(localized: "+\(value) × \(reps) reps · \(sets)", comment: "Target: added weight × rep range · number of sets")
            case .assisted where weight > 0:
                return String(localized: "\(value) assist × \(reps) reps · \(sets)", comment: "Target: assistance × rep range · number of sets")
            case .assisted:
                return String(localized: "No assist × \(reps) reps · \(sets)", comment: "Target without assistance: rep range · number of sets")
            default:
                break
            }
        }
        if kind == .start {
            return String(localized: "\(sets) × \(reps) reps", comment: "Target: number of sets × rep range")
        }
        return String(localized: "\(reps) reps · \(sets)", comment: "Target: rep range · number of sets")
    }
}

// MARK: - Load model

/// Converts between the number entered and the load moved, so progression steps can be
/// sized on the real load (e.g. 2.5 % of body weight + belt weight for weighted pull-ups).
struct LoadModel {
    let type: LoadType
    /// Body weight × share, in kg; `nil` when unknown or not counted.
    let base: Double?

    init(type: LoadType, base: Double?) {
        self.type = type
        self.base = base
    }

    init(exercise: Exercise, bodyWeightKg: Double?) {
        type = exercise.loadType
        if let bodyWeightKg, exercise.bodyweightShare > 0 {
            base = bodyWeightKg * exercise.bodyweightShare
        } else {
            base = nil
        }
    }

    /// +1 when a bigger number is harder (weight), −1 when smaller is harder (assistance).
    var direction: Double { type == .assisted ? -1 : 1 }

    func effective(_ entered: Double) -> Double {
        switch type {
        case .weight: entered
        case .bodyweight: (base ?? 0) + entered
        case .assisted: base.map { max(0, $0 - entered) } ?? 0
        }
    }

    /// A harder target: at least one step, or `fraction` of the load moved,
    /// rounded to the step in the display unit.
    func harder(_ enteredKg: Double, fraction: Double, step: Double, unit: WeightUnit) -> Double {
        let current = unit.fromKg(enteredKg)
        let delta = max(step, unit.fromKg(effective(enteredKg)) * fraction)
        var target = ((current + direction * delta) / step).rounded() * step
        if direction > 0, target <= current + 0.001 { target = current + step }
        if direction < 0, target >= current - 0.001 { target = current - step }
        return unit.toKg(max(target, 0))
    }

    /// An easier target: `fraction` of the load moved (at least one step), rounded to the step.
    func easier(_ enteredKg: Double, fraction: Double, step: Double, unit: WeightUnit) -> Double {
        let current = unit.fromKg(enteredKg)
        let delta = max(step, unit.fromKg(effective(enteredKg)) * fraction)
        var target = ((current - direction * delta) / step).rounded() * step
        if direction > 0, target >= current - 0.001 { target = current - step }
        if direction < 0, target <= current + 0.001 { target = current + step }
        return unit.toKg(max(target, 0))
    }
}

// MARK: - Engine

/// Evidence-based load progression (see ScienceView for the rationale and references).
///
/// Rules, applied to the hardest working sets of the last session:
/// 1. Every set reached the top of the rep range → make it harder and restart at the bottom.
///    The jump is sized by effort: one step after sets to failure, about 2.5 % normally,
///    about 5 % when sets ended 3+ reps short of failure.
/// 2. Sets were easy (average ≥ 4 reps in reserve) and within range → make it harder (~5 %).
/// 3. Below the bottom of the range → repeat; if that happens twice in a row, make it ~5 % easier.
/// 4. Same load for 3 sessions without any e1RM improvement → deload ~10 %.
/// 5. Otherwise → keep the load and add reps (double progression); 2 reps when sets were easy.
///
/// "Harder" means more weight, more added weight, or less assistance.
enum ProgressionEngine {
    static func sessions(for exercise: Exercise, before cutoff: Date? = nil) -> [SessionSummary] {
        let loadType = exercise.loadType
        return exercise.allEntries.compactMap { entry -> SessionSummary? in
            guard let workout = entry.workout, workout.endedAt != nil else { return nil }
            if let cutoff, workout.startedAt >= cutoff { return nil }
            let sets = entry.completedWorkingSets.map { SetSnapshot($0) }
            guard !sets.isEmpty else { return nil }
            return SessionSummary(id: entry.persistentModelID, date: workout.startedAt, sets: sets, loadType: loadType, notes: entry.notes)
        }
        .sorted { $0.date < $1.date }
    }

    static func averageRIR(_ sets: [SetSnapshot]) -> Double? {
        let values = sets.compactMap(\.rir)
        guard !values.isEmpty else { return nil }
        return Double(values.reduce(0, +)) / Double(values.count)
    }

    static func recommend(for exercise: Exercise, sessions: [SessionSummary], settings: TrainingSettings) -> Recommendation {
        let range = exercise.repRange
        let low = range.lowerBound, high = range.upperBound
        let reps = Fmt.reps(range)
        let type = exercise.loadType
        let unit = settings.unit
        let step = settings.step(for: exercise)
        let model = LoadModel(exercise: exercise, bodyWeightKg: settings.bodyWeightKg)
        func w(_ kg: Double) -> String { Fmt.weight(kg, unit) }
        // Paragraphs are whole sentences joined with spaces, so each one translates on its own.
        func text(_ parts: String?...) -> String { parts.compactMap { $0 }.joined(separator: " ") }
        func make(_ kind: Recommendation.Kind, _ target: Double?, sets: Int, repStep: Int = 1, _ headline: String, _ reason: String) -> Recommendation {
            Recommendation(kind: kind, targetWeightKg: target, repRange: range, targetSets: sets, loadType: type, repStep: repStep, headline: headline, reason: reason)
        }
        let bodyWeightTip: String? = type != .weight && settings.bodyWeightKg == nil && exercise.bodyweightShare > 0
            ? String(localized: "Log your body weight (Settings → Body weight) so these sets count toward volume and estimated 1RM.")
            : nil

        guard let last = sessions.last else {
            let advice: String
            switch type {
            case .weight:
                advice = String(localized: "Choose a load you could lift for about \(high) reps with 2–3 reps left in the tank, and do 2–4 working sets.")
            case .bodyweight:
                advice = String(localized: "Do 2–4 sets, stopping each about 1–3 reps short of failure. Aim for \(reps) reps; if you can't reach \(low), use an easier or assisted variation.")
            case .assisted:
                advice = String(localized: "Pick the assistance that lets you do about \(high) reps with 2–3 reps left in the tank, and do 2–4 working sets.")
            }
            return make(.start, nil, sets: 3, String(localized: "First session"),
                        text(advice, String(localized: "The next recommendation is built from what you log."), bodyWeightTip))
        }

        let setCount = min(max(last.sets.count, 1), 6)
        let top = last.topWeightKg
        let topReps = last.topSets.map(\.reps).min() ?? 0
        let rir = averageRIR(last.topSets)
        let rirShort = Int((rir ?? 3).rounded())

        // Preserve the actual top/back-off sequence instead of prescribing the
        // hardest load for every set. Warm-ups were already excluded.
        if last.topSets.count != last.sets.count {
            return make(.hold, nil, sets: setCount, String(localized: "Repeat set weights"),
                        String(localized: "Your working weights varied. Repeat each set at its own weight before increasing."))
        }

        // Unloaded work (bodyweight only, or no weight entered): progress reps, then add load.
        if top <= 0 && type != .assisted {
            if topReps >= high {
                let target = unit.toKg(step)
                return make(.addLoadBodyweight, target, sets: setCount, String(localized: "Add load"),
                            text(String(localized: "You hit \(high)+ reps on every set. Add a little weight (\(w(target)) on a belt, vest or held dumbbell) or switch to a harder variation, then build back up from \(low) reps."), bodyWeightTip))
            }
            let easy = (rir ?? 0) >= 3
            return make(.addReps, nil, sets: setCount, repStep: easy ? 2 : 1, String(localized: "Add reps"),
                        text(easy ? String(localized: "Your sets ended about \(rirShort) reps short of failure, so aim for two more reps per set.")
                                  : String(localized: "Beat last session by at least one rep on one or more sets."),
                             String(localized: "Once every set reaches \(high) reps, it's time to add load."), bodyWeightTip))
        }

        // Assisted with no assistance left.
        if type == .assisted && top <= 0 {
            if topReps >= low {
                return make(.increaseLoad, 0, sets: setCount, String(localized: "Go unassisted"),
                            String(localized: "You're doing these with no assistance. Log them as the regular bodyweight exercise from now on, and keep building reps there."))
            }
            return make(.addReps, 0, sets: setCount, String(localized: "Add reps"),
                        String(localized: "Keep working without assistance and add a rep where you can. If you can't reach \(low) reps, add a little assistance back."))
        }

        func harderHeadline(_ target: Double) -> String {
            switch type {
            case .assisted: target <= 0 ? String(localized: "Try it unassisted") : String(localized: "Reduce assistance")
            case .bodyweight: String(localized: "Add weight")
            case .weight: String(localized: "Increase weight")
            }
        }

        // 1. Top of the range on every set.
        if topReps >= high {
            let fraction: Double
            let effortNote: String?
            switch rir {
            case .some(let value) where value <= 0.5:
                fraction = 0
                effortNote = String(localized: "Your sets went to failure, so take the smallest step.")
            case .some(let value) where value >= 3:
                fraction = 0.05
                effortNote = String(localized: "Your sets ended about \(Int(value.rounded())) reps short of failure, so take a bigger step.")
            default:
                fraction = 0.025
                effortNote = nil
            }
            let target = model.harder(top, fraction: fraction, step: step, unit: unit)
            let from = w(top), to = w(target)
            let advice: String
            switch type {
            case .assisted:
                advice = String(localized: "You reached \(high) reps on every set with \(from) assistance. Reduce the assistance (\(from) → \(to)) and work back up from \(low) reps. This is double progression.")
            case .bodyweight:
                advice = String(localized: "You reached \(high) reps on every set with \(from) added. Increase the added weight (\(from) → \(to)) and work back up from \(low) reps. This is double progression.")
            case .weight:
                advice = String(localized: "You reached \(high) reps on every set at \(from). Increase the weight (\(from) → \(to)) and work back up from \(low) reps. This is double progression.")
            }
            return make(.increaseLoad, target, sets: setCount, harderHeadline(target), text(advice, effortNote, bodyWeightTip))
        }

        // 2. Sets were far from failure → progress sooner.
        if let rir, rir >= 4, topReps >= low {
            let target = model.harder(top, fraction: 0.05, step: step, unit: unit)
            return make(.increaseLoad, target, sets: setCount, harderHeadline(target),
                        text(String(localized: "Your sets ended about \(Int(rir.rounded())) reps short of failure. Working sets are most productive within roughly 0–3 reps of failure, so make it harder (\(w(top)) → \(w(target)))."), bodyWeightTip))
        }

        // 3. Below the bottom of the range.
        if topReps < low {
            let previous = sessions.dropLast().last
            let missedTwice = previous.map { session in
                abs(session.topWeightKg - top) < 0.01 && (session.topSets.map(\.reps).min() ?? 0) < low
            } ?? false
            if missedTwice {
                let target = model.easier(top, fraction: 0.05, step: step, unit: unit)
                return make(.reduceLoad, target, sets: setCount, type == .assisted ? String(localized: "Add assistance") : String(localized: "Reduce weight"),
                            text(String(localized: "Two sessions in a row below \(low) reps at \(w(top)). Go to \(w(target)) so your sets land in the \(reps)-rep range, then progress again from there."), bodyWeightTip))
            }
            return make(.hold, top, sets: setCount, type == .assisted ? String(localized: "Repeat assistance") : String(localized: "Repeat weight"),
                        text(String(localized: "Stay at \(w(top)) and aim for at least \(low) reps on every set before making it harder."), bodyWeightTip))
        }

        // 4. Plateau.
        if isStalled(sessions, top: top) {
            let target = model.easier(top, fraction: 0.10, step: step, unit: unit)
            return make(.deload, target, sets: setCount, String(localized: "Plateau: deload"),
                        String(localized: "No progress at \(w(top)) for 3 sessions. Make it about 10 % easier (\(w(top)) → \(w(target))) and focus on clean, fast reps for a session or two, then build back up. If plateaus keep coming back, look at sleep, recovery and weekly volume, or swap in a similar variation."))
        }

        // 5. Within range → add reps at the same load.
        let easy = (rir ?? 0) >= 3
        return make(.addReps, top, sets: setCount, repStep: easy ? 2 : 1, String(localized: "Add reps"),
                    text(easy ? String(localized: "Your sets ended about \(rirShort) reps short of failure: stay at \(w(top)) and aim for two more reps per set.")
                              : String(localized: "Keep \(w(top)) and add a rep to one or more sets."),
                         String(localized: "When every set reaches \(high) reps, make it harder."), bodyWeightTip))
    }

    /// True when the last three sessions used the same top load and neither of the later two beat the first.
    static func isStalled(_ sessions: [SessionSummary], top: Double) -> Bool {
        guard sessions.count >= 3 else { return false }
        let lastThree = Array(sessions.suffix(3))
        guard lastThree.allSatisfy({ abs($0.topWeightKg - top) < 0.01 }) else { return false }
        let first = lastThree[0]
        let later = lastThree.dropFirst()
        if first.bestE1RM > 0 {
            return later.map(\.bestE1RM).max() ?? 0 <= first.bestE1RM + 0.01
        }
        // No load known (e.g. assisted without body weight): compare reps instead.
        return later.map(\.totalReps).max() ?? 0 <= first.totalReps
    }
}

// MARK: - Per-exercise context used while logging

struct ExerciseHistoryContext {
    let recommendation: Recommendation
    /// Working sets from the most recent session, in order.
    let lastSets: [SetSnapshot]
    let bestE1RM: Double
    /// Best rep count on sets without a known load (for bodyweight PRs).
    let bestUnloadedReps: Int
    /// The exercise note from the most recent session, if any.
    let lastNote: String?

    static func build(for exercise: Exercise, before cutoff: Date?, settings: TrainingSettings) -> ExerciseHistoryContext {
        let sessions = ProgressionEngine.sessions(for: exercise, before: cutoff)
        let note = sessions.last(where: { !$0.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })?.notes
        return ExerciseHistoryContext(
            recommendation: ProgressionEngine.recommend(for: exercise, sessions: sessions, settings: settings),
            lastSets: sessions.last?.sets ?? [],
            bestE1RM: sessions.map(\.bestE1RM).max() ?? 0,
            bestUnloadedReps: sessions.flatMap(\.sets).filter { $0.loadKg <= 0 }.map(\.reps).max() ?? 0,
            lastNote: note
        )
    }
}
