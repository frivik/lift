import Foundation
import SwiftData

enum WeightUnit: String, CaseIterable, Identifiable {
    case kg, lb

    var id: String { rawValue }
    var symbol: String { rawValue }

    static let kgPerLb = 0.45359237

    /// Pounds in the US, kilograms elsewhere.
    static var localeDefault: WeightUnit {
        Locale.current.measurementSystem == .us ? .lb : .kg
    }

    func fromKg(_ kg: Double) -> Double { self == .kg ? kg : kg / Self.kgPerLb }
    func toKg(_ value: Double) -> Double { self == .kg ? value : value * Self.kgPerLb }
}

enum SettingsKey {
    static let unit = "settings.unit"
    /// Barbell / plate-loaded step (the original "smallest weight jump").
    static let incrementKg = "settings.incrementKg"
    static let incrementLb = "settings.incrementLb"
    static let stepDumbbellKg = "settings.stepDumbbellKg"
    static let stepDumbbellLb = "settings.stepDumbbellLb"
    static let stepMachineKg = "settings.stepMachineKg"
    static let stepMachineLb = "settings.stepMachineLb"
    static let stepKettlebellKg = "settings.stepKettlebellKg"
    static let stepKettlebellLb = "settings.stepKettlebellLb"
    static let barKg = "settings.barKg"
    static let barLb = "settings.barLb"
    static let platesKg = "settings.platesKg"
    static let platesLb = "settings.platesLb"
    static let restMode = "settings.restMode"
    static let smartRest = "settings.smartRest"
    static let restCompound = "settings.restCompound"
    static let restIsolation = "settings.restIsolation"
    static let autoRest = "settings.autoRest"
    static let liveActivity = "settings.liveActivity"
    static let compoundMin = "settings.compoundMin"
    static let compoundMax = "settings.compoundMax"
    static let isolationMin = "settings.isolationMin"
    static let isolationMax = "settings.isolationMax"
    static let healthEnabled = "settings.healthEnabled"
    static let watchAutoLaunch = "settings.watchAutoLaunch"
    static let currentBodyWeightKg = "bodyweight.currentKg"
}

enum Defaults {
    static let incrementKg = 2.5
    static let incrementLb = 5.0
    static let stepDumbbellKg = 2.0
    static let stepDumbbellLb = 5.0
    static let stepMachineKg = 5.0
    static let stepMachineLb = 10.0
    static let stepKettlebellKg = 4.0
    static let stepKettlebellLb = 5.0
    static let barKg = 20.0
    static let barLb = 45.0
    static let restCompound = RestMode.muscle.compound
    static let restIsolation = RestMode.muscle.isolation
    static let autoRest = true
    static let liveActivity = true
    static let watchAutoLaunch = true
    static let compoundMin = 6
    static let compoundMax = 10
    static let isolationMin = 10
    static let isolationMax = 15
    static let bodyweightRange = 8...15
    static let assistedRange = 6...12
}

/// Groups of equipment that share a weight step.
enum StepCategory: String, CaseIterable, Identifiable {
    case plates, dumbbell, machine, kettlebell

    var id: String { rawValue }

    var name: String {
        switch self {
        case .plates: String(localized: "Barbell & plates")
        case .dumbbell: String(localized: "Dumbbells")
        case .machine: String(localized: "Machines & cables")
        case .kettlebell: String(localized: "Kettlebells")
        }
    }

    var symbol: String {
        switch self {
        case .plates: "circle.circle"
        case .dumbbell: "dumbbell.fill"
        case .machine: "square.stack.3d.up.fill"
        case .kettlebell: "scalemass.fill"
        }
    }

    func keys() -> (kg: String, lb: String) {
        switch self {
        case .plates: (SettingsKey.incrementKg, SettingsKey.incrementLb)
        case .dumbbell: (SettingsKey.stepDumbbellKg, SettingsKey.stepDumbbellLb)
        case .machine: (SettingsKey.stepMachineKg, SettingsKey.stepMachineLb)
        case .kettlebell: (SettingsKey.stepKettlebellKg, SettingsKey.stepKettlebellLb)
        }
    }

    func defaultStep(_ unit: WeightUnit) -> Double {
        switch (self, unit) {
        case (.plates, .kg): Defaults.incrementKg
        case (.plates, .lb): Defaults.incrementLb
        case (.dumbbell, .kg): Defaults.stepDumbbellKg
        case (.dumbbell, .lb): Defaults.stepDumbbellLb
        case (.machine, .kg): Defaults.stepMachineKg
        case (.machine, .lb): Defaults.stepMachineLb
        case (.kettlebell, .kg): Defaults.stepKettlebellKg
        case (.kettlebell, .lb): Defaults.stepKettlebellLb
        }
    }

    static func of(_ equipment: Equipment, loadType: LoadType) -> StepCategory {
        if loadType == .assisted { return .machine }
        switch equipment {
        case .dumbbell: return .dumbbell
        case .machine, .cable, .band: return .machine
        case .kettlebell: return .kettlebell
        case .barbell, .ezBar, .trapBar, .smith, .bodyweight, .other: return .plates
        }
    }
}

/// Bar weight and plates available, for the plate calculator.
enum PlateSettings {
    static func standardPlates(_ unit: WeightUnit) -> [Double] {
        unit == .kg ? [25, 20, 15, 10, 5, 2.5, 1.25, 0.5] : [45, 35, 25, 10, 5, 2.5]
    }

    static func defaultEnabled(_ unit: WeightUnit) -> [Double] {
        unit == .kg ? [25, 20, 15, 10, 5, 2.5, 1.25] : [45, 35, 25, 10, 5, 2.5]
    }

    static func encode(_ plates: [Double]) -> String {
        plates.sorted(by: >).map { String($0) }.joined(separator: ",")
    }

    static func decode(_ text: String) -> [Double] {
        text.split(separator: ",").compactMap { Double($0) }.filter { $0 > 0 }.sorted(by: >)
    }

    static func plates(_ unit: WeightUnit, defaults: UserDefaults = .standard) -> [Double] {
        let key = unit == .kg ? SettingsKey.platesKg : SettingsKey.platesLb
        guard let text = defaults.string(forKey: key) else { return defaultEnabled(unit) }
        return decode(text)
    }

    static func bar(_ unit: WeightUnit, defaults: UserDefaults = .standard) -> Double {
        let key = unit == .kg ? SettingsKey.barKg : SettingsKey.barLb
        return defaults.object(forKey: key) == nil ? (unit == .kg ? Defaults.barKg : Defaults.barLb) : defaults.double(forKey: key)
    }
}

/// The latest body weight, mirrored into UserDefaults so model code can read it cheaply.
enum BodyWeightStore {
    static var currentKg: Double? {
        let value = UserDefaults.standard.double(forKey: SettingsKey.currentBodyWeightKg)
        return value > 0 ? value : nil
    }

    /// Recomputes the current body weight from the most recent entry.
    @MainActor
    static func refresh(from context: ModelContext) {
        var descriptor = FetchDescriptor<BodyWeightEntry>(sortBy: [SortDescriptor(\.date, order: .reverse)])
        descriptor.fetchLimit = 1
        let latest = (try? context.fetch(descriptor))?.first
        if let latest, latest.weightKg > 0 {
            UserDefaults.standard.set(latest.weightKg, forKey: SettingsKey.currentBodyWeightKg)
        } else {
            UserDefaults.standard.removeObject(forKey: SettingsKey.currentBodyWeightKg)
        }
    }

    @MainActor
    static func log(_ kg: Double, date: Date = .now, source: String = "manual", context: ModelContext) {
        guard kg > 0 else { return }
        context.insert(BodyWeightEntry(date: date, weightKg: kg, source: source))
        context.saveReportingErrors()
        refresh(from: context)
    }
}

/// A snapshot of the user's training preferences, read from UserDefaults
/// (the same store `@AppStorage` writes to).
struct TrainingSettings {
    var unit: WeightUnit
    var steps: [StepCategory: Double]
    var restCompound: Int
    var restIsolation: Int
    var autoRest: Bool
    var compoundRange: ClosedRange<Int>
    var isolationRange: ClosedRange<Int>
    var bodyWeightKg: Double?
    var smartRest = false

    /// The barbell step, in the display unit (kept for older call sites).
    var increment: Double { steps[.plates] ?? StepCategory.plates.defaultStep(unit) }

    static var current: TrainingSettings { load(from: .standard) }

    static func load(from defaults: UserDefaults) -> TrainingSettings {
        func double(_ key: String, _ fallback: Double) -> Double {
            defaults.object(forKey: key) == nil ? fallback : defaults.double(forKey: key)
        }
        func int(_ key: String, _ fallback: Int) -> Int {
            defaults.object(forKey: key) == nil ? fallback : defaults.integer(forKey: key)
        }
        func range(_ low: Int, _ high: Int) -> ClosedRange<Int> {
            let lower = max(1, low)
            return lower...max(lower, high)
        }
        let unit = WeightUnit(rawValue: defaults.string(forKey: SettingsKey.unit) ?? "") ?? .localeDefault
        var steps: [StepCategory: Double] = [:]
        for category in StepCategory.allCases {
            let key = unit == .kg ? category.keys().kg : category.keys().lb
            steps[category] = max(0.25, double(key, category.defaultStep(unit)))
        }
        let mode = RestMode(rawValue: defaults.string(forKey: SettingsKey.restMode) ?? "") ?? .muscle
        let bodyWeight = defaults.double(forKey: SettingsKey.currentBodyWeightKg)
        return TrainingSettings(
            unit: unit,
            steps: steps,
            restCompound: int(SettingsKey.restCompound, mode.compound),
            restIsolation: int(SettingsKey.restIsolation, mode.isolation),
            autoRest: defaults.object(forKey: SettingsKey.autoRest) == nil ? Defaults.autoRest : defaults.bool(forKey: SettingsKey.autoRest),
            compoundRange: range(int(SettingsKey.compoundMin, Defaults.compoundMin), int(SettingsKey.compoundMax, Defaults.compoundMax)),
            isolationRange: range(int(SettingsKey.isolationMin, Defaults.isolationMin), int(SettingsKey.isolationMax, Defaults.isolationMax)),
            bodyWeightKg: bodyWeight > 0 ? bodyWeight : nil,
            smartRest: defaults.bool(forKey: SettingsKey.smartRest)
        )
    }

    /// Weight step for an exercise, in the display unit: the exercise's own step if set,
    /// otherwise the step for its equipment.
    func step(for exercise: Exercise) -> Double {
        if let override = exercise.weightStepKg, override > 0 {
            return max(0.25, (unit.fromKg(override) * 4).rounded() / 4)
        }
        return steps[StepCategory.of(exercise.equipment, loadType: exercise.loadType)] ?? increment
    }

    func defaultRepRange(for exercise: Exercise) -> ClosedRange<Int> {
        switch exercise.loadType {
        case .bodyweight: return Defaults.bodyweightRange
        case .assisted: return Defaults.assistedRange
        case .weight: return exercise.mechanic == .compound ? compoundRange : isolationRange
        }
    }

    func restSeconds(for exercise: Exercise?) -> Int {
        let fallback = exercise?.mechanic == .isolation ? restIsolation : restCompound
        return min(600, max(30, exercise?.restOverride ?? fallback))
    }
}
