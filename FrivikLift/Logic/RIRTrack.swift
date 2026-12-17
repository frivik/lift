import Foundation

/// One exercise, working-set position, entered load and rep count.
/// The stored 5 is a ceiling (5+), so never calculate an exact delta.
struct RIRTrack: Identifiable {
    struct Point: Identifiable {
        let date: Date
        let rir: Int
        var id: Date { date }
    }

    struct Key: Hashable {
        let index: Int
        let reps: Int
        let grams: Int
        let bodyGrams: Int?
        let type: LoadType
    }

    let id: Key
    let set: SetSnapshot
    let points: [Point]

    static func label(_ value: Int) -> String { value >= 5 ? "5+" : "\(value)" }

    static func series(_ sessions: [SessionSummary]) -> [RIRTrack] {
        var samples: [Key: [Point]] = [:]
        var sets: [Key: SetSnapshot] = [:]
        for session in sessions.sorted(by: { $0.date < $1.date }) {
            for (index, set) in session.sets.enumerated() {
                guard let rir = set.rir, (0...5).contains(rir), set.reps > 0 else { continue }
                // Do not infer past body weight from today's Health value.
                if set.loadType != .weight && set.recordedBodyWeightKg == nil { continue }
                let key = Key(index: index, reps: set.reps, grams: Int((set.weightKg * 1000).rounded()),
                              bodyGrams: set.loadType == .weight ? nil : set.recordedBodyWeightKg.map { Int(($0 * 1000).rounded()) },
                              type: set.loadType)
                guard samples[key]?.last?.date != session.date else { continue }
                samples[key, default: []].append(Point(date: session.date, rir: rir))
                sets[key] = set
            }
        }
        return samples.compactMap { key, values -> RIRTrack? in
            guard values.count > 1, let set = sets[key] else { return nil }
            return RIRTrack(id: key, set: set, points: values)
        }.sorted { a, b in
            let lhs = a.points.last?.date ?? .distantPast
            let rhs = b.points.last?.date ?? .distantPast
            return lhs == rhs ? a.id.index < b.id.index : lhs > rhs
        }
    }

    func title(_ unit: WeightUnit) -> String {
        var result = Fmt.set(set, unit)
        if set.weightKg > 0 {
            let prefix = set.loadType == .assisted ? "−" : set.loadType == .bodyweight ? "+" : ""
            result = prefix + Fmt.weight(set.weightKg, unit) + " × \(set.reps)"
        }
        if let kg = set.recordedBodyWeightKg, set.loadType != .weight {
            result += " · " + String(localized: "Body weight") + " " + Fmt.weight(kg, unit)
        }
        return result
    }
}
