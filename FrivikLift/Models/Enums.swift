import SwiftUI

enum BodyRegion: String, CaseIterable, Identifiable {
    case push, pull, legs, core

    var id: String { rawValue }

    var name: String {
        switch self {
        case .push: String(localized: "Push", comment: "Body region (group of muscles)")
        case .pull: String(localized: "Pull", comment: "Body region (group of muscles)")
        case .legs: String(localized: "Legs", comment: "Body region (group of muscles)")
        case .core: String(localized: "Core", comment: "Body region (group of muscles)")
        }
    }

    var color: Color {
        switch self {
        case .push: Color(red: 1.00, green: 0.42, blue: 0.29)
        case .pull: Color(red: 0.25, green: 0.56, blue: 1.00)
        case .legs: Color(red: 0.13, green: 0.74, blue: 0.53)
        case .core: Color(red: 0.62, green: 0.45, blue: 1.00)
        }
    }

    var symbol: String {
        switch self {
        case .push: "figure.strengthtraining.traditional"
        case .pull: "figure.rower"
        case .legs: "figure.step.training"
        case .core: "figure.core.training"
        }
    }
}

enum Muscle: String, CaseIterable, Identifiable, Codable {
    case chest, frontDelts, sideDelts, triceps
    case lats, upperBack, traps, rearDelts, biceps, forearms
    case quads, glutes, hamstrings, adductors, calves
    case abs, obliques, lowerBack

    var id: String { rawValue }

    var name: String {
        switch self {
        case .chest: String(localized: "Chest", comment: "Muscle group")
        case .frontDelts: String(localized: "Front Delts", comment: "Muscle group")
        case .sideDelts: String(localized: "Side Delts", comment: "Muscle group")
        case .triceps: String(localized: "Triceps", comment: "Muscle group")
        case .lats: String(localized: "Lats", comment: "Muscle group")
        case .upperBack: String(localized: "Upper Back", comment: "Muscle group")
        case .traps: String(localized: "Traps", comment: "Muscle group")
        case .rearDelts: String(localized: "Rear Delts", comment: "Muscle group")
        case .biceps: String(localized: "Biceps", comment: "Muscle group")
        case .forearms: String(localized: "Forearms", comment: "Muscle group")
        case .quads: String(localized: "Quads", comment: "Muscle group")
        case .glutes: String(localized: "Glutes", comment: "Muscle group")
        case .hamstrings: String(localized: "Hamstrings", comment: "Muscle group")
        case .adductors: String(localized: "Adductors", comment: "Muscle group")
        case .calves: String(localized: "Calves", comment: "Muscle group")
        case .abs: String(localized: "Abs", comment: "Muscle group")
        case .obliques: String(localized: "Obliques", comment: "Muscle group")
        case .lowerBack: String(localized: "Lower Back", comment: "Muscle group")
        }
    }

    var region: BodyRegion {
        switch self {
        case .chest, .frontDelts, .sideDelts, .triceps: .push
        case .lats, .upperBack, .traps, .rearDelts, .biceps, .forearms: .pull
        case .quads, .glutes, .hamstrings, .adductors, .calves: .legs
        case .abs, .obliques, .lowerBack: .core
        }
    }
}

enum Equipment: String, CaseIterable, Identifiable, Codable {
    case barbell, dumbbell, machine, cable, bodyweight, kettlebell, smith, ezBar, trapBar, band, other

    var id: String { rawValue }

    var name: String {
        switch self {
        case .barbell: String(localized: "Barbell", comment: "Exercise equipment")
        case .dumbbell: String(localized: "Dumbbell", comment: "Exercise equipment")
        case .machine: String(localized: "Machine", comment: "Exercise equipment")
        case .cable: String(localized: "Cable", comment: "Exercise equipment")
        case .bodyweight: String(localized: "Bodyweight", comment: "Exercise equipment")
        case .kettlebell: String(localized: "Kettlebell", comment: "Exercise equipment")
        case .smith: String(localized: "Smith Machine", comment: "Exercise equipment")
        case .ezBar: String(localized: "EZ Bar", comment: "Exercise equipment")
        case .trapBar: String(localized: "Trap Bar", comment: "Exercise equipment")
        case .band: String(localized: "Band", comment: "Exercise equipment")
        case .other: String(localized: "Other", comment: "Exercise equipment")
        }
    }
}

enum Mechanic: String, CaseIterable, Identifiable, Codable {
    case compound, isolation

    var id: String { rawValue }

    var name: String {
        switch self {
        case .compound: String(localized: "Compound", comment: "Exercise type")
        case .isolation: String(localized: "Isolation", comment: "Exercise type")
        }
    }
}

/// How the number entered for a set relates to the load moved.
enum LoadType: String, CaseIterable, Identifiable, Codable {
    /// The entered number is the load (barbell, dumbbell, machine…).
    case weight
    /// Body weight plus optional added weight (belt, vest).
    case bodyweight
    /// Body weight minus assistance (assisted machine, band).
    case assisted

    var id: String { rawValue }

    var name: String {
        switch self {
        case .weight: String(localized: "Weight", comment: "How the load of an exercise is counted")
        case .bodyweight: String(localized: "Bodyweight + added weight", comment: "How the load of an exercise is counted")
        case .assisted: String(localized: "Assisted (machine or band)", comment: "How the load of an exercise is counted")
        }
    }

    /// Short column header for the number entered.
    func columnTitle(_ unit: WeightUnit) -> String {
        switch self {
        case .weight: unit.symbol
        case .bodyweight: "+\(unit.symbol)"
        case .assisted: "−\(unit.symbol)"
        }
    }

    /// Explains what to enter.
    var entryHint: String {
        switch self {
        case .weight: String(localized: "Enter the weight lifted.", comment: "How the load of an exercise is counted")
        case .bodyweight: String(localized: "Enter added weight (belt, vest, dumbbell); leave empty for body weight only.", comment: "How the load of an exercise is counted")
        case .assisted: String(localized: "Enter the assistance shown on the machine (or your band's rating). Less assistance = harder.", comment: "How the load of an exercise is counted")
        }
    }
}

/// Broad movement pattern, used for exercise icons.
enum MovementPattern: String, CaseIterable {
    case horizontalPush, verticalPush, fly, verticalPull, horizontalPull, raise
    case armIsolation, squat, hinge, legIsolation, hip, calf, core, carry, olympic

    var symbol: String {
        switch self {
        case .horizontalPush: "figure.boxing"
        case .verticalPush: "figure.mixed.cardio"
        case .fly, .raise: "figure.arms.open"
        case .verticalPull: "figure.play"
        case .horizontalPull: "figure.rower"
        case .armIsolation: "dumbbell.fill"
        case .squat: "figure.strengthtraining.functional"
        case .hinge: "figure.wrestling"
        case .legIsolation: "figure.cross.training"
        case .hip: "figure.flexibility"
        case .calf: "figure.step.training"
        case .core: "figure.core.training"
        case .carry: "figure.walk"
        case .olympic: "figure.strengthtraining.traditional"
        }
    }

    static func classify(_ exercise: Exercise) -> MovementPattern {
        classify(name: exercise.name, muscle: exercise.muscle)
    }

    static func classify(name: String, muscle: Muscle) -> MovementPattern {
        let n = name.lowercased()
        func has(_ words: String...) -> Bool { words.contains { n.contains($0) } }

        if has("clean", "thruster", "snatch", "push press") { return .olympic }
        if has("carry", "walk") && !has("lunge") { return .carry }
        if has("calf") { return .calf }
        if has("leg raise", "knee raise", "crunch", "sit-up", "plank", "rollout", "twist", "woodchop", "pallof", "dead bug", "v-up", "toes-to-bar", "side bend", "rotation", "superman") { return .core }
        if has("pull-up", "chin-up", "pulldown", "muscle-up", "pullover") { return .verticalPull }
        if has("row", "face pull", "pull-apart", "rear delt", "reverse pec", "reverse dumbbell fly") { return .horizontalPull }
        if has("lateral raise", "front raise", "y-raise", "shrug") { return .raise }
        if has("fly", "crossover", "pec deck") { return .fly }
        if has("overhead press", "shoulder press", "arnold", "pike", "handstand", "landmine press", "military") { return .verticalPush }
        if has("leg curl", "leg extension", "single-leg curl", "nordic", "sissy") { return .legIsolation }
        if has("abduction", "adduction", "kickback") && muscle != .triceps { return .hip }
        if has("deadlift", "good morning", "hip thrust", "bridge", "swing", "pull-through", "extension", "hyper", "rack pull", "glute-ham") && muscle != .triceps && muscle != .quads { return .hinge }
        if has("squat", "leg press", "lunge", "step-up", "split") { return .squat }
        if has("press", "push-up", "dip", "bench") { return .horizontalPush }
        if muscle == .biceps || muscle == .triceps || muscle == .forearms { return .armIsolation }
        switch muscle.region {
        case .push: return .horizontalPush
        case .pull: return .horizontalPull
        case .legs: return .squat
        case .core: return .core
        }
    }
}
