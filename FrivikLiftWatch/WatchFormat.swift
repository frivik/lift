import Foundation

/// Weights arrive in kg; they are shown and entered in the phone's unit (kg or lb).
enum WatchFormat {
    static func number(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...2)).grouping(.never))
    }

    static func display(_ kg: Double, pounds: Bool) -> Double {
        pounds ? kg / WatchLink.kgPerLb : kg
    }

    static func kg(fromDisplay value: Double, pounds: Bool) -> Double {
        pounds ? value * WatchLink.kgPerLb : value
    }

    /// The crown step in the display unit, to the nearest quarter.
    static func step(_ exercise: WatchExercise, pounds: Bool) -> Double {
        max(0.25, (display(exercise.stepKg, pounds: pounds) * 4).rounded() / 4)
    }

    /// "62.5 kg × 6", "+10 kg × 8" (added weight), "−20 kg × 8" (assistance) or "8 reps".
    static func set(_ set: WatchSet, in exercise: WatchExercise, unit: String, pounds: Bool) -> String {
        guard set.weightKg > 0 else { return String(localized: "\(set.reps) reps") }
        let value = number(display(set.weightKg, pounds: pounds))
        let prefix = exercise.loadLabel.hasPrefix("+") ? "+" : (exercise.loadLabel.hasPrefix("−") ? "−" : "")
        return "\(prefix)\(value) \(unit) × \(set.reps)"
    }
}
