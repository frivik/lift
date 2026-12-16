import Foundation

struct CatalogEntry {
    let name: String
    let muscle: Muscle
    let secondary: [Muscle]
    let equipment: Equipment
    let mechanic: Mechanic
    var loadType: LoadType? = nil

    var key: String { ExerciseCatalog.slug(name) }

    var resolvedLoadType: LoadType {
        loadType ?? (equipment == .bodyweight ? .bodyweight : .weight)
    }

    /// Share of body weight moved (see `ExerciseCatalog.bodyweightShares`).
    var bodyweightFactor: Double? {
        resolvedLoadType == .weight ? nil : (ExerciseCatalog.bodyweightShares[name] ?? 0)
    }
}

/// The built-in exercise library. Exercises are seeded into the database on launch.
/// Keys are derived from names, so do not rename an exercise once it has shipped.
enum ExerciseCatalog {
    static func slug(_ text: String) -> String {
        var result = ""
        var lastWasDash = false
        for character in text.lowercased() {
            if character.isASCII && (character.isLetter || character.isNumber) {
                result.append(character)
                lastWasDash = false
            } else if !lastWasDash && !result.isEmpty {
                result.append("-")
                lastWasDash = true
            }
        }
        while result.hasSuffix("-") { result.removeLast() }
        return result
    }

    private static func e(_ name: String, _ muscle: Muscle, _ secondary: [Muscle], _ equipment: Equipment, _ mechanic: Mechanic = .compound, load: LoadType? = nil) -> CatalogEntry {
        CatalogEntry(name: name, muscle: muscle, secondary: secondary, equipment: equipment, mechanic: mechanic, loadType: load)
    }

    /// Approximate share of body weight moved by bodyweight exercises, used to estimate
    /// the load (and so 1RM and volume). Push-up values follow ground-reaction-force
    /// measurements (Ebben et al., 2011: standard push-up ≈ 64 % of body weight,
    /// knees ≈ 49 %, hands elevated ≈ 41–55 %, feet elevated ≈ 70–74 %). Hanging and
    /// dipping movements lift close to full body weight. Exercises not listed count
    /// only added weight (mostly core work, where the load is hard to define).
    /// All values can be changed per exercise.
    static let bodyweightShares: [String: Double] = [
        "Push-Up": 0.64, "Knee Push-Up": 0.49, "Incline Push-Up": 0.48, "Decline Push-Up": 0.72,
        "Deficit Push-Up": 0.66, "Diamond Push-Up": 0.64, "Pike Push-Up": 0.70, "Handstand Push-Up": 0.95,
        "Chest Dip": 0.95, "Triceps Dip": 0.95, "Bench Dip": 0.50,
        "Pull-Up": 0.95, "Chin-Up": 0.95, "Neutral-Grip Pull-Up": 0.95, "Muscle-Up": 0.95,
        "Assisted Pull-Up": 0.95, "Assisted Chin-Up": 0.95, "Band-Assisted Pull-Up": 0.95, "Assisted Dip": 0.95,
        "Inverted Row": 0.55,
        "Bodyweight Squat": 0.85, "Pistol Squat": 0.85, "Single-Leg Calf Raise": 1.0,
        "Glute Bridge": 0.50, "Single-Leg Hip Thrust": 0.60, "Back Extension": 0.50,
    ]

    static let all: [CatalogEntry] = [
        // MARK: Chest
        e("Barbell Bench Press", .chest, [.triceps, .frontDelts], .barbell),
        e("Incline Barbell Bench Press", .chest, [.frontDelts, .triceps], .barbell),
        e("Decline Barbell Bench Press", .chest, [.triceps], .barbell),
        e("Paused Bench Press", .chest, [.triceps, .frontDelts], .barbell),
        e("Floor Press", .chest, [.triceps], .barbell),
        e("Dumbbell Bench Press", .chest, [.triceps, .frontDelts], .dumbbell),
        e("Incline Dumbbell Press", .chest, [.frontDelts, .triceps], .dumbbell),
        e("Decline Dumbbell Press", .chest, [.triceps], .dumbbell),
        e("Dumbbell Fly", .chest, [.frontDelts], .dumbbell, .isolation),
        e("Incline Dumbbell Fly", .chest, [.frontDelts], .dumbbell, .isolation),
        e("Dumbbell Pullover", .chest, [.lats], .dumbbell, .isolation),
        e("Machine Chest Press", .chest, [.triceps, .frontDelts], .machine),
        e("Incline Machine Press", .chest, [.frontDelts, .triceps], .machine),
        e("Smith Machine Bench Press", .chest, [.triceps, .frontDelts], .smith),
        e("Smith Machine Incline Press", .chest, [.frontDelts, .triceps], .smith),
        e("Pec Deck", .chest, [], .machine, .isolation),
        e("Cable Crossover", .chest, [.frontDelts], .cable, .isolation),
        e("Low-to-High Cable Fly", .chest, [.frontDelts], .cable, .isolation),
        e("High-to-Low Cable Fly", .chest, [], .cable, .isolation),
        e("Seated Cable Fly", .chest, [], .cable, .isolation),
        e("Push-Up", .chest, [.triceps, .frontDelts], .bodyweight),
        e("Knee Push-Up", .chest, [.triceps, .frontDelts], .bodyweight),
        e("Incline Push-Up", .chest, [.triceps, .frontDelts], .bodyweight),
        e("Decline Push-Up", .chest, [.frontDelts, .triceps], .bodyweight),
        e("Deficit Push-Up", .chest, [.triceps, .frontDelts], .bodyweight),
        e("Chest Dip", .chest, [.triceps, .frontDelts], .bodyweight),
        e("Assisted Dip", .chest, [.triceps, .frontDelts], .machine, load: .assisted),

        // MARK: Back
        e("Pull-Up", .lats, [.biceps, .upperBack], .bodyweight),
        e("Chin-Up", .lats, [.biceps, .upperBack], .bodyweight),
        e("Neutral-Grip Pull-Up", .lats, [.biceps, .upperBack], .bodyweight),
        e("Muscle-Up", .lats, [.triceps, .chest, .biceps], .bodyweight),
        e("Assisted Pull-Up", .lats, [.biceps, .upperBack], .machine, load: .assisted),
        e("Assisted Chin-Up", .lats, [.biceps, .upperBack], .machine, load: .assisted),
        e("Band-Assisted Pull-Up", .lats, [.biceps, .upperBack], .band, load: .assisted),
        e("Lat Pulldown", .lats, [.biceps, .upperBack], .cable),
        e("Close-Grip Lat Pulldown", .lats, [.biceps, .upperBack], .cable),
        e("Wide-Grip Lat Pulldown", .lats, [.upperBack, .biceps], .cable),
        e("Single-Arm Lat Pulldown", .lats, [.biceps], .cable),
        e("Machine Lat Pulldown", .lats, [.biceps, .upperBack], .machine),
        e("Straight-Arm Pulldown", .lats, [], .cable, .isolation),
        e("Machine Pullover", .lats, [], .machine, .isolation),
        e("Barbell Row", .upperBack, [.lats, .biceps, .rearDelts, .lowerBack], .barbell),
        e("Pendlay Row", .upperBack, [.lats, .biceps, .lowerBack], .barbell),
        e("Seal Row", .upperBack, [.lats, .rearDelts, .biceps], .barbell),
        e("T-Bar Row", .upperBack, [.lats, .biceps], .barbell),
        e("Meadows Row", .lats, [.upperBack, .biceps], .barbell),
        e("One-Arm Dumbbell Row", .lats, [.upperBack, .biceps], .dumbbell),
        e("Chest-Supported Dumbbell Row", .upperBack, [.lats, .rearDelts, .biceps], .dumbbell),
        e("Seated Cable Row", .upperBack, [.lats, .biceps], .cable),
        e("Wide-Grip Cable Row", .upperBack, [.rearDelts, .lats], .cable),
        e("Single-Arm Cable Row", .lats, [.upperBack, .biceps], .cable),
        e("Chest-Supported Machine Row", .upperBack, [.lats, .biceps], .machine),
        e("Machine High Row", .lats, [.upperBack, .biceps], .machine),
        e("Smith Machine Row", .upperBack, [.lats, .biceps], .smith),
        e("Inverted Row", .upperBack, [.lats, .biceps], .bodyweight),
        e("Barbell Shrug", .traps, [], .barbell, .isolation),
        e("Dumbbell Shrug", .traps, [], .dumbbell, .isolation),
        e("Smith Machine Shrug", .traps, [], .smith, .isolation),
        e("Trap Bar Shrug", .traps, [], .trapBar, .isolation),
        e("Rack Pull", .lowerBack, [.glutes, .hamstrings, .traps, .forearms], .barbell),
        e("Back Extension", .lowerBack, [.glutes, .hamstrings], .bodyweight, .isolation),
        e("Superman", .lowerBack, [.glutes], .bodyweight, .isolation),
        e("Good Morning", .hamstrings, [.glutes, .lowerBack], .barbell),

        // MARK: Shoulders
        e("Overhead Press", .frontDelts, [.triceps, .sideDelts], .barbell),
        e("Seated Barbell Overhead Press", .frontDelts, [.triceps, .sideDelts], .barbell),
        e("Push Press", .frontDelts, [.triceps, .quads, .sideDelts], .barbell),
        e("Seated Dumbbell Shoulder Press", .frontDelts, [.triceps, .sideDelts], .dumbbell),
        e("Standing Dumbbell Shoulder Press", .frontDelts, [.triceps, .sideDelts], .dumbbell),
        e("Arnold Press", .frontDelts, [.sideDelts, .triceps], .dumbbell),
        e("Machine Shoulder Press", .frontDelts, [.triceps, .sideDelts], .machine),
        e("Smith Machine Shoulder Press", .frontDelts, [.triceps, .sideDelts], .smith),
        e("Landmine Press", .frontDelts, [.chest, .triceps], .barbell),
        e("Kettlebell Overhead Press", .frontDelts, [.triceps, .sideDelts], .kettlebell),
        e("Pike Push-Up", .frontDelts, [.triceps], .bodyweight),
        e("Handstand Push-Up", .frontDelts, [.triceps, .traps], .bodyweight),
        e("Dumbbell Lateral Raise", .sideDelts, [], .dumbbell, .isolation),
        e("Cable Lateral Raise", .sideDelts, [], .cable, .isolation),
        e("Machine Lateral Raise", .sideDelts, [], .machine, .isolation),
        e("Lean-Away Lateral Raise", .sideDelts, [], .dumbbell, .isolation),
        e("Cable Y-Raise", .sideDelts, [.traps, .rearDelts], .cable, .isolation),
        e("Upright Row", .sideDelts, [.traps, .biceps], .barbell),
        e("Cable Upright Row", .sideDelts, [.traps], .cable),
        e("Dumbbell Front Raise", .frontDelts, [], .dumbbell, .isolation),
        e("Cable Front Raise", .frontDelts, [], .cable, .isolation),
        e("Plate Front Raise", .frontDelts, [], .other, .isolation),
        e("Reverse Dumbbell Fly", .rearDelts, [.upperBack], .dumbbell, .isolation),
        e("Reverse Pec Deck", .rearDelts, [.upperBack], .machine, .isolation),
        e("Cable Rear Delt Fly", .rearDelts, [.upperBack], .cable, .isolation),
        e("Face Pull", .rearDelts, [.upperBack, .traps], .cable, .isolation),
        e("Rear Delt Row", .rearDelts, [.upperBack, .biceps], .dumbbell),
        e("Band Pull-Apart", .rearDelts, [.upperBack], .band, .isolation),

        // MARK: Biceps
        e("Barbell Curl", .biceps, [.forearms], .barbell, .isolation),
        e("EZ-Bar Curl", .biceps, [.forearms], .ezBar, .isolation),
        e("Dumbbell Curl", .biceps, [.forearms], .dumbbell, .isolation),
        e("Hammer Curl", .biceps, [.forearms], .dumbbell, .isolation),
        e("Incline Dumbbell Curl", .biceps, [], .dumbbell, .isolation),
        e("Concentration Curl", .biceps, [], .dumbbell, .isolation),
        e("Spider Curl", .biceps, [], .dumbbell, .isolation),
        e("Preacher Curl", .biceps, [], .ezBar, .isolation),
        e("Machine Preacher Curl", .biceps, [], .machine, .isolation),
        e("Machine Biceps Curl", .biceps, [], .machine, .isolation),
        e("Cable Curl", .biceps, [.forearms], .cable, .isolation),
        e("Bayesian Cable Curl", .biceps, [], .cable, .isolation),
        e("Rope Hammer Curl", .biceps, [.forearms], .cable, .isolation),
        e("Reverse Curl", .forearms, [.biceps], .ezBar, .isolation),

        // MARK: Triceps
        e("Close-Grip Bench Press", .triceps, [.chest, .frontDelts], .barbell),
        e("JM Press", .triceps, [.chest], .barbell),
        e("Triceps Pushdown", .triceps, [], .cable, .isolation),
        e("Rope Pushdown", .triceps, [], .cable, .isolation),
        e("Single-Arm Cable Pushdown", .triceps, [], .cable, .isolation),
        e("Overhead Cable Triceps Extension", .triceps, [], .cable, .isolation),
        e("Skull Crusher", .triceps, [], .ezBar, .isolation),
        e("Overhead Dumbbell Triceps Extension", .triceps, [], .dumbbell, .isolation),
        e("Dumbbell Kickback", .triceps, [], .dumbbell, .isolation),
        e("Machine Triceps Extension", .triceps, [], .machine, .isolation),
        e("Seated Dip Machine", .triceps, [.chest, .frontDelts], .machine),
        e("Triceps Dip", .triceps, [.chest, .frontDelts], .bodyweight),
        e("Bench Dip", .triceps, [.chest, .frontDelts], .bodyweight),
        e("Diamond Push-Up", .triceps, [.chest, .frontDelts], .bodyweight),

        // MARK: Forearms
        e("Wrist Curl", .forearms, [], .dumbbell, .isolation),
        e("Reverse Wrist Curl", .forearms, [], .dumbbell, .isolation),
        e("Farmer's Carry", .forearms, [.traps, .abs], .dumbbell),

        // MARK: Quads
        e("Back Squat", .quads, [.glutes, .adductors, .lowerBack], .barbell),
        e("Front Squat", .quads, [.glutes, .upperBack], .barbell),
        e("Pause Squat", .quads, [.glutes, .adductors], .barbell),
        e("Safety Bar Squat", .quads, [.glutes, .upperBack], .barbell),
        e("Zercher Squat", .quads, [.glutes, .upperBack, .abs], .barbell),
        e("Goblet Squat", .quads, [.glutes, .adductors], .dumbbell),
        e("Sumo Goblet Squat", .quads, [.adductors, .glutes], .dumbbell),
        e("Hack Squat", .quads, [.glutes], .machine),
        e("Pendulum Squat", .quads, [.glutes], .machine),
        e("Belt Squat", .quads, [.glutes, .adductors], .machine),
        e("Smith Machine Squat", .quads, [.glutes], .smith),
        e("Leg Press", .quads, [.glutes, .adductors], .machine),
        e("Single-Leg Leg Press", .quads, [.glutes], .machine),
        e("Leg Extension", .quads, [], .machine, .isolation),
        e("Bulgarian Split Squat", .quads, [.glutes, .adductors], .dumbbell),
        e("Smith Machine Split Squat", .quads, [.glutes], .smith),
        e("Walking Lunge", .quads, [.glutes, .adductors], .dumbbell),
        e("Reverse Lunge", .quads, [.glutes], .dumbbell),
        e("Barbell Lunge", .quads, [.glutes, .adductors], .barbell),
        e("Step-Up", .quads, [.glutes], .dumbbell),
        e("Bodyweight Squat", .quads, [.glutes], .bodyweight),
        e("Pistol Squat", .quads, [.glutes], .bodyweight),
        e("Sissy Squat", .quads, [], .bodyweight, .isolation),
        e("Reverse Nordic", .quads, [], .bodyweight, .isolation),
        e("Thruster", .quads, [.glutes, .frontDelts, .triceps], .barbell),

        // MARK: Glutes & Hamstrings
        e("Deadlift", .glutes, [.hamstrings, .lowerBack, .quads, .traps, .forearms], .barbell),
        e("Sumo Deadlift", .glutes, [.quads, .adductors, .hamstrings, .lowerBack], .barbell),
        e("Trap Bar Deadlift", .glutes, [.quads, .hamstrings, .lowerBack, .traps], .trapBar),
        e("Romanian Deadlift", .hamstrings, [.glutes, .lowerBack], .barbell),
        e("Dumbbell Romanian Deadlift", .hamstrings, [.glutes, .lowerBack], .dumbbell),
        e("Stiff-Leg Deadlift", .hamstrings, [.glutes, .lowerBack], .barbell),
        e("Single-Leg Romanian Deadlift", .hamstrings, [.glutes], .dumbbell),
        e("Smith Machine Romanian Deadlift", .hamstrings, [.glutes, .lowerBack], .smith),
        e("Lying Leg Curl", .hamstrings, [.calves], .machine, .isolation),
        e("Seated Leg Curl", .hamstrings, [], .machine, .isolation),
        e("Standing Single-Leg Curl", .hamstrings, [], .machine, .isolation),
        e("Nordic Hamstring Curl", .hamstrings, [], .bodyweight, .isolation),
        e("Glute-Ham Raise", .hamstrings, [.glutes], .bodyweight),
        e("Kettlebell Swing", .glutes, [.hamstrings, .lowerBack], .kettlebell),
        e("Barbell Hip Thrust", .glutes, [.hamstrings], .barbell),
        e("Machine Hip Thrust", .glutes, [.hamstrings], .machine),
        e("Smith Machine Hip Thrust", .glutes, [.hamstrings], .smith),
        e("Single-Leg Hip Thrust", .glutes, [.hamstrings], .bodyweight),
        e("Glute Bridge", .glutes, [.hamstrings], .bodyweight),
        e("Cable Pull-Through", .glutes, [.hamstrings], .cable),
        e("Cable Glute Kickback", .glutes, [], .cable, .isolation),
        e("Glute Kickback Machine", .glutes, [], .machine, .isolation),
        e("Hip Abduction Machine", .glutes, [], .machine, .isolation),
        e("Reverse Hyperextension", .glutes, [.hamstrings, .lowerBack], .machine),
        e("Hip Adduction Machine", .adductors, [], .machine, .isolation),
        e("Cable Hip Adduction", .adductors, [], .cable, .isolation),
        e("Power Clean", .glutes, [.quads, .hamstrings, .traps, .upperBack], .barbell),
        e("Hang Clean", .glutes, [.quads, .traps, .upperBack], .barbell),

        // MARK: Calves
        e("Standing Calf Raise", .calves, [], .machine, .isolation),
        e("Seated Calf Raise", .calves, [], .machine, .isolation),
        e("Leg Press Calf Raise", .calves, [], .machine, .isolation),
        e("Smith Machine Calf Raise", .calves, [], .smith, .isolation),
        e("Donkey Calf Raise", .calves, [], .machine, .isolation),
        e("Single-Leg Calf Raise", .calves, [], .bodyweight, .isolation),

        // MARK: Core
        e("Crunch", .abs, [], .bodyweight, .isolation),
        e("Cable Crunch", .abs, [], .cable, .isolation),
        e("Machine Crunch", .abs, [], .machine, .isolation),
        e("Sit-Up", .abs, [], .bodyweight, .isolation),
        e("Decline Sit-Up", .abs, [], .bodyweight, .isolation),
        e("Reverse Crunch", .abs, [], .bodyweight, .isolation),
        e("Hanging Leg Raise", .abs, [.forearms], .bodyweight, .isolation),
        e("Hanging Knee Raise", .abs, [.forearms], .bodyweight, .isolation),
        e("Lying Leg Raise", .abs, [], .bodyweight, .isolation),
        e("Toes-to-Bar", .abs, [.lats, .forearms], .bodyweight),
        e("V-Up", .abs, [], .bodyweight, .isolation),
        e("Ab Wheel Rollout", .abs, [.lats], .other),
        e("Dead Bug", .abs, [], .bodyweight, .isolation),
        e("Bicycle Crunch", .abs, [.obliques], .bodyweight, .isolation),
        e("Russian Twist", .obliques, [.abs], .bodyweight, .isolation),
        e("Cable Woodchopper", .obliques, [.abs], .cable, .isolation),
        e("Pallof Press", .obliques, [.abs], .cable, .isolation),
        e("Dumbbell Side Bend", .obliques, [], .dumbbell, .isolation),
        e("Landmine Rotation", .obliques, [.abs, .frontDelts], .barbell),
    ]
}
