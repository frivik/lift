import Foundation
import HealthKit
import SwiftData

/// Optional Apple Health integration: saves finished workouts (as strength training)
/// and reads/writes body weight. Needs the HealthKit capability on the app target,
/// which requires a paid Apple Developer account; without it, authorization fails
/// with a clear message and nothing else changes.
@MainActor
final class HealthService {
    static let shared = HealthService()

    private let store = HKHealthStore()
    private let bodyMass = HKQuantityType(.bodyMass)

    var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    var isEnabled: Bool { UserDefaults.standard.bool(forKey: SettingsKey.healthEnabled) }

    enum HealthError: LocalizedError {
        case unavailable
        case missingEntitlement

        var errorDescription: String? {
            switch self {
            case .unavailable:
                String(localized: "Apple Health isn't available on this device.")
            case .missingEntitlement:
                String(localized: "This build of Frivik Lift doesn't include the HealthKit capability. In Xcode, add it under Signing & Capabilities (needs a paid Apple Developer account), then build again.")
            }
        }
    }

    /// Asks for permission to save workouts and read/write body weight.
    func requestAuthorization() async throws {
        guard isAvailable else { throw HealthError.unavailable }
        guard Bundle.main.object(forInfoDictionaryKey: "NSHealthUpdateUsageDescription") != nil else {
            throw HealthError.missingEntitlement
        }
        do {
            try await store.requestAuthorization(toShare: [HKObjectType.workoutType(), bodyMass], read: [bodyMass])
        } catch {
            let text = (error as NSError).localizedDescription.lowercased()
            if text.contains("entitlement") { throw HealthError.missingEntitlement }
            throw error
        }
    }

    // MARK: Workouts

    /// Saves a finished workout to Health in the background if the integration is on.
    func saveIfEnabled(_ workout: Workout, context: ModelContext) {
        guard isEnabled, isAvailable, !workout.savedToHealth, let end = workout.endedAt else { return }
        let start = workout.startedAt
        let name = workout.name
        Task {
            do {
                try await saveWorkout(name: name, start: start, end: end)
                workout.savedToHealth = true
                context.saveReportingErrors()
            } catch {
                // Not fatal: the workout is still in Frivik Lift. It can be retried from Settings.
            }
        }
    }

    private func saveWorkout(name: String, start: Date, end: Date) async throws {
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = .traditionalStrengthTraining
        configuration.locationType = .indoor
        let builder = HKWorkoutBuilder(healthStore: store, configuration: configuration, device: .local())
        try await builder.beginCollection(at: start)
        try await builder.addMetadata([HKMetadataKeyWorkoutBrandName: "Frivik Lift", "FrivikLiftWorkoutName": name])
        try await builder.endCollection(at: end)
        _ = try await builder.finishWorkout()
    }

    /// Saves every finished workout that isn't in Health yet. Returns how many were saved.
    func saveMissingWorkouts(context: ModelContext) async -> Int {
        guard isEnabled, isAvailable else { return 0 }
        let descriptor = FetchDescriptor<Workout>(predicate: #Predicate { $0.endedAt != nil && $0.savedToHealth == false })
        let workouts = (try? context.fetch(descriptor)) ?? []
        var saved = 0
        for workout in workouts {
            guard let end = workout.endedAt else { continue }
            do {
                try await saveWorkout(name: workout.name, start: workout.startedAt, end: end)
                workout.savedToHealth = true
                saved += 1
            } catch {
                break
            }
        }
        context.saveReportingErrors()
        return saved
    }

    // MARK: Body weight

    /// The most recent body weight in Health, if any.
    func latestBodyWeight() async throws -> (kg: Double, date: Date)? {
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: bodyMass)],
            sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)],
            limit: 1
        )
        guard let sample = try await descriptor.result(for: store).first else { return nil }
        return (sample.quantity.doubleValue(for: .gramUnit(with: .kilo)), sample.endDate)
    }

    func saveBodyWeight(kg: Double, date: Date) {
        guard isEnabled, isAvailable, kg > 0 else { return }
        let sample = HKQuantitySample(type: bodyMass, quantity: HKQuantity(unit: .gramUnit(with: .kilo), doubleValue: kg), start: date, end: date)
        store.save(sample) { _, _ in }
    }

    /// Imports the latest Health body weight if it is newer than the latest one in Frivik Lift.
    @discardableResult
    func importBodyWeight(context: ModelContext) async -> Bool {
        guard isEnabled, isAvailable, let latest = try? await latestBodyWeight() else { return false }
        var descriptor = FetchDescriptor<BodyWeightEntry>(sortBy: [SortDescriptor(\.date, order: .reverse)])
        descriptor.fetchLimit = 1
        if let newest = (try? context.fetch(descriptor))?.first, newest.date >= latest.date.addingTimeInterval(-60) {
            return false
        }
        BodyWeightStore.log(latest.kg, date: latest.date, source: "health", context: context)
        return true
    }
}
