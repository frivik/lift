import Foundation
import HealthKit

/// The watch's workout session: live heart rate and calories, Activity ring credit, and the
/// strength-training workout saved to Health (with heart rate) when the workout ends.
@MainActor
@Observable
final class WorkoutSession: NSObject {
    static let shared = WorkoutSession()

    private(set) var isRunning = false
    /// The phone workout this session belongs to (nil right after the phone launched the watch app).
    private(set) var workoutID: String?
    private(set) var heartRate: Double?
    private(set) var activeKcal: Double?

    /// Called when the heart rate or calories change, or the session starts or stops.
    @ObservationIgnored var onChange: (() -> Void)?

    @ObservationIgnored private let healthStore = HKHealthStore()
    @ObservationIgnored private var session: HKWorkoutSession?
    @ObservationIgnored private var builder: HKLiveWorkoutBuilder?
    @ObservationIgnored private var isStarting = false
    /// Set when starting failed (e.g. no Health access), so it isn't retried on every update.
    @ObservationIgnored private var startFailed = false

    private static let workoutIDKey = "session.workoutID"

    private var configuration: HKWorkoutConfiguration {
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = .traditionalStrengthTraining
        configuration.locationType = .indoor
        return configuration
    }

    private func requestAuthorization() async -> Bool {
        guard HKHealthStore.isHealthDataAvailable() else { return false }
        let share: Set<HKSampleType> = [HKObjectType.workoutType(), HKQuantityType(.activeEnergyBurned), HKQuantityType(.heartRate)]
        let read: Set<HKObjectType> = [HKQuantityType(.heartRate), HKQuantityType(.activeEnergyBurned)]
        do {
            try await healthStore.requestAuthorization(toShare: share, read: read)
            return true
        } catch {
            return false
        }
    }

    /// Starts tracking. `startDate` is when the workout began on the phone (if recent).
    func start(workoutID: String?, startDate: Date?) async {
        if isRunning {
            if self.workoutID == nil, let workoutID { adopt(workoutID) }
            return
        }
        guard !isStarting, !startFailed else { return }
        isStarting = true
        defer { isStarting = false }
        guard await requestAuthorization() else {
            startFailed = true
            return
        }
        // A session may still be running from before the app was relaunched; watchOS won't
        // start a second one, so pick that one up instead.
        await recover()
        if isRunning {
            if let workoutID, self.workoutID != workoutID { adopt(workoutID) }
            return
        }
        do {
            let session = try HKWorkoutSession(healthStore: healthStore, configuration: configuration)
            let builder = session.associatedWorkoutBuilder()
            builder.dataSource = HKLiveWorkoutDataSource(healthStore: healthStore, workoutConfiguration: configuration)
            session.delegate = self
            builder.delegate = self
            self.session = session
            self.builder = builder
            // Count from when the workout began, unless that was long ago (e.g. left running).
            var start = Date.now
            if let startDate, startDate < start, start.timeIntervalSince(startDate) < 4 * 3600 {
                start = startDate
            }
            session.startActivity(with: start)
            try await builder.beginCollection(at: start)
            isRunning = true
            heartRate = nil
            activeKcal = nil
            if let workoutID { adopt(workoutID) } else { self.workoutID = nil }
            onChange?()
        } catch {
            self.session = nil
            self.builder = nil
            startFailed = true
        }
    }

    /// Allows another attempt (when the app comes back to the screen).
    func allowRetry() {
        startFailed = false
    }

    /// Ties a session started without a workout (launched from the phone) to the phone's workout.
    func adopt(_ workoutID: String) {
        self.workoutID = workoutID
        UserDefaults.standard.set(workoutID, forKey: Self.workoutIDKey)
        onChange?()
    }

    /// Ends the session and saves the workout to Health (or discards it).
    func end(save: Bool, name: String?) async {
        guard let session, let builder, isRunning else { return }
        isRunning = false
        self.session = nil
        self.builder = nil
        workoutID = nil
        heartRate = nil
        UserDefaults.standard.removeObject(forKey: Self.workoutIDKey)
        onChange?()
        session.end()
        do {
            try await builder.endCollection(at: .now)
            if save {
                var metadata: [String: Any] = [HKMetadataKeyWorkoutBrandName: "Frivik Lift"]
                if let name, !name.isEmpty { metadata["FrivikLiftWorkoutName"] = name }
                try await builder.addMetadata(metadata)
                _ = try await builder.finishWorkout()
            } else {
                builder.discardWorkout()
            }
        } catch {
            builder.discardWorkout()
        }
    }

    /// Picks up a session that was running when the watch app quit unexpectedly.
    func recover() async {
        guard !isRunning, let recovered = try? await healthStore.recoverActiveWorkoutSession() else { return }
        let builder = recovered.associatedWorkoutBuilder()
        builder.dataSource = HKLiveWorkoutDataSource(healthStore: healthStore, workoutConfiguration: configuration)
        recovered.delegate = self
        builder.delegate = self
        session = recovered
        self.builder = builder
        isRunning = true
        workoutID = UserDefaults.standard.string(forKey: Self.workoutIDKey)
        onChange?()
    }

    private func collected(_ statistics: HKStatistics) {
        switch statistics.quantityType {
        case HKQuantityType(.heartRate):
            heartRate = statistics.mostRecentQuantity()?.doubleValue(for: HKUnit.count().unitDivided(by: .minute()))
        case HKQuantityType(.activeEnergyBurned):
            activeKcal = statistics.sumQuantity()?.doubleValue(for: .kilocalorie())
        default:
            return
        }
        onChange?()
    }

    private func sessionFailed() {
        isRunning = false
        session = nil
        builder = nil
        workoutID = nil
        heartRate = nil
        UserDefaults.standard.removeObject(forKey: Self.workoutIDKey)
        onChange?()
    }
}

extension WorkoutSession: HKWorkoutSessionDelegate {
    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState, from fromState: HKWorkoutSessionState, date: Date) {}

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
        Task { @MainActor in self.sessionFailed() }
    }
}

extension WorkoutSession: HKLiveWorkoutBuilderDelegate {
    nonisolated func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}

    nonisolated func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder, didCollectDataOf collectedTypes: Set<HKSampleType>) {
        let statistics = collectedTypes.compactMap { type -> HKStatistics? in
            guard let type = type as? HKQuantityType else { return nil }
            return workoutBuilder.statistics(for: type)
        }
        Task { @MainActor in
            for item in statistics { self.collected(item) }
        }
    }
}
