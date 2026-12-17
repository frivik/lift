import Foundation

enum RestMode: String, CaseIterable, Identifiable {
    case efficient, muscle, strength
    var id: String { rawValue }
    var name: String {
        switch self {
        case .efficient: String(localized: "Time efficient")
        case .muscle: String(localized: "Muscle growth")
        case .strength: String(localized: "Maximum strength")
        }
    }

    var compound: Int {
        switch self { case .efficient: 90; case .muscle: 120; case .strength: 180 }
    }
    var isolation: Int {
        switch self { case .efficient: 60; case .muscle: 75; case .strength: 120 }
    }

    func apply(to defaults: UserDefaults = .standard) {
        defaults.set(rawValue, forKey: SettingsKey.restMode)
        defaults.set(compound, forKey: SettingsKey.restCompound)
        defaults.set(isolation, forKey: SettingsKey.restIsolation)
    }
}

enum RestPlan {
    /// A suggestion for the next session, never an automatic change to the user's plan.
    static func suggestLongerRest(_ sets: [SetSnapshot]) -> Bool {
        guard sets.count >= 3, let first = sets.first, let last = sets.last,
              first.reps > 0, last.reps > 0,
              sets.allSatisfy({ abs($0.weightKg - first.weightKg) < 0.001 }),
              last.reps <= first.reps - 2 else { return false }
        return Double(last.reps) / Double(first.reps) <= 0.75
    }
}
