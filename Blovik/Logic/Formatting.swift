import Foundation

enum Fmt {
    /// Locale-aware number with up to `maxFractionDigits` decimals and no grouping separators.
    static func number(_ value: Double, maxFractionDigits: Int = 2) -> String {
        value.formatted(.number.precision(.fractionLength(0...maxFractionDigits)).grouping(.never))
    }

    static func weight(_ kg: Double, _ unit: WeightUnit, showUnit: Bool = true) -> String {
        let value = number(unit.fromKg(kg))
        return showUnit ? "\(value) \(unit.symbol)" : value
    }

    /// Estimated values are shown with one decimal; more would suggest false precision.
    static func estimate(_ kg: Double, _ unit: WeightUnit) -> String {
        "\(number(unit.fromKg(kg), maxFractionDigits: 1)) \(unit.symbol)"
    }

    /// One-letter badge for warm-up sets.
    static var warmupLetter: String { String(localized: "W", comment: "One-letter badge for a warm-up set (W = warm-up)") }

    // Counted nouns. Each is one catalog entry with plural variants per language.
    static func sets(_ count: Int) -> String { String(localized: "\(count) sets") }
    static func workouts(_ count: Int) -> String { String(localized: "\(count) workouts") }
    static func routines(_ count: Int) -> String { String(localized: "\(count) routines") }
    static func exercises(_ count: Int) -> String { String(localized: "\(count) exercises") }
    static func bodyWeights(_ count: Int) -> String { String(localized: "\(count) body weight entries") }

    /// Short form for large totals, e.g. "12.4K kg".
    static func compactWeight(_ kg: Double, _ unit: WeightUnit) -> String {
        let value = unit.fromKg(kg).formatted(.number.notation(.compactName).precision(.fractionLength(0...1)))
        return "\(value) \(unit.symbol)"
    }

    /// "60 × 8", "+10 × 8" (added weight), "−20 × 8" (assistance) or "8 reps".
    static func set(_ snapshot: SetSnapshot, _ unit: WeightUnit) -> String {
        guard snapshot.weightKg > 0 else { return String(localized: "\(snapshot.reps) reps") }
        let value = weight(snapshot.weightKg, unit, showUnit: false)
        switch snapshot.loadType {
        case .weight: return "\(value) × \(snapshot.reps)"
        case .bodyweight: return "+\(value) × \(snapshot.reps)"
        case .assisted: return "−\(value) × \(snapshot.reps)"
        }
    }

    /// "1 hr, 5 min" in the user's language.
    static func duration(_ interval: TimeInterval) -> String {
        let minutes = (Int(interval) / 60) * 60
        return Duration.seconds(minutes).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated, zeroValueUnits: .hide, fractionalPart: .hide))
            .ifEmpty(Duration.seconds(0).formatted(.units(allowed: [.minutes], width: .abbreviated)))
    }

    static func clock(seconds: Int) -> String {
        String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    static func reps(_ range: ClosedRange<Int>) -> String {
        range.lowerBound == range.upperBound ? "\(range.lowerBound)" : "\(range.lowerBound)–\(range.upperBound)"
    }
}

extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

extension String {
    func ifEmpty(_ fallback: @autoclosure () -> String) -> String { isEmpty ? fallback() : self }
}
