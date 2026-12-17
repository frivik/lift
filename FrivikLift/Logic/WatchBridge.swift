import Foundation
import HealthKit
import SwiftData
import SwiftUI
import WatchConnectivity

/// The phone's side of the Apple Watch connection (see `Shared/WatchLink.swift`).
///
/// The logbook lives on the phone. This sends the watch the workout in progress, carries out
/// what the user does on the watch (check off a set, rest, start, finish) and receives heart
/// rate from the watch's workout session.
@MainActor
@Observable
final class WatchBridge: NSObject {
    static let shared = WatchBridge()

    /// Latest heart rate from the watch, and when it arrived.
    private(set) var heartRate: Double?
    private(set) var heartRateDate: Date?
    /// A workout session (heart rate, Activity rings) runs on the watch.
    private(set) var isWatchTracking = false
    private(set) var isPaired = false
    private(set) var isWatchAppInstalled = false

    @ObservationIgnored private var container: ModelContainer?
    @ObservationIgnored private weak var appState: AppState?
    @ObservationIgnored private var session: WCSession? { WCSession.isSupported() ? WCSession.default : nil }
    @ObservationIgnored private var histories: [String: ExerciseHistoryContext] = [:]
    @ObservationIgnored private var historiesWorkoutID: PersistentIdentifier?
    @ObservationIgnored private var lastSent: WatchState?
    @ObservationIgnored private var lastEnded: WatchEnded?
    @ObservationIgnored private var syncTask: Task<Void, Never>?
    @ObservationIgnored private var lastMetricsDate = Date.distantPast
    @ObservationIgnored private let healthStore = HKHealthStore()

    private static let ackKey = "watch.ackSeq"
    private static let trackingKey = "watch.trackingWorkoutID"
    private static let handledKey = "watch.handledSeqs"

    /// Recently handled command numbers (kept across launches, so repeats are ignored).
    private var handledSeqs: Set<Int> {
        get { Set(UserDefaults.standard.array(forKey: Self.handledKey) as? [Int] ?? []) }
        set { UserDefaults.standard.set(Array(newValue.sorted().suffix(200)), forKey: Self.handledKey) }
    }

    private var ackSeq: Int {
        get { UserDefaults.standard.integer(forKey: Self.ackKey) }
        set { UserDefaults.standard.set(newValue, forKey: Self.ackKey) }
    }

    /// The workout the watch session belongs to (kept across launches of the phone app).
    private var trackingWorkoutID: String? {
        get { UserDefaults.standard.string(forKey: Self.trackingKey) }
        set { UserDefaults.standard.set(newValue, forKey: Self.trackingKey) }
    }

    var isAutoLaunchEnabled: Bool {
        let defaults = UserDefaults.standard
        return defaults.object(forKey: SettingsKey.watchAutoLaunch) == nil ? Defaults.watchAutoLaunch : defaults.bool(forKey: SettingsKey.watchAutoLaunch)
    }

    func start(container: ModelContainer, appState: AppState) {
        self.container = container
        self.appState = appState
        isWatchTracking = trackingWorkoutID != nil
        appState.restTimer.onChange = { [weak self] in self?.scheduleSync() }
        guard let session else { return }
        session.delegate = self
        session.activate()
    }

    // MARK: Events from the app

    /// Whether the watch is tracking this workout (and so saves it to Health).
    func isTracking(_ workout: Workout) -> Bool {
        guard let trackingWorkoutID else { return false }
        return trackingWorkoutID == Self.id(of: workout)
    }

    func workoutStarted(fromWatch: Bool) {
        scheduleSync()
        // Started on the phone: open Frivik Lift on the watch so it starts its workout session.
        guard !fromWatch, isAutoLaunchEnabled, isPaired, isWatchAppInstalled, HKHealthStore.isHealthDataAvailable() else { return }
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = .traditionalStrengthTraining
        configuration.locationType = .indoor
        healthStore.startWatchApp(with: configuration) { _, _ in }
    }

    func workoutEnded(_ workout: Workout, kept: Bool) {
        let id = Self.id(of: workout)
        lastEnded = WatchEnded(workoutID: id, kept: kept, endedAt: workout.endedAt ?? .now)
        if trackingWorkoutID == id {
            trackingWorkoutID = nil
            isWatchTracking = false
            heartRate = nil
            heartRateDate = nil
        }
        histories = [:]
        historiesWorkoutID = nil
        scheduleSync()
    }

    /// Sends the current state to the watch shortly (changes in quick succession are combined).
    func scheduleSync() {
        syncTask?.cancel()
        syncTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 250_000_000)
            guard !Task.isCancelled else { return }
            self?.sync()
        }
    }

    /// Changes whenever something the watch shows changes (used by the workout screen).
    static func fingerprint(of workout: Workout) -> Int {
        var hasher = Hasher()
        hasher.combine(workout.name)
        for entry in workout.orderedExercises {
            hasher.combine(entry.order)
            hasher.combine(entry.supersetGroup)
            hasher.combine(entry.exercise?.key)
            for item in entry.orderedSets {
                hasher.combine(item.weightKg)
                hasher.combine(item.enteredZeroWeight)
                hasher.combine(item.reps)
                hasher.combine(item.rir)
                hasher.combine(item.isWarmup)
                hasher.combine(item.isCompleted)
            }
        }
        return hasher.finalize()
    }

    // MARK: Sending state

    private func sync() {
        guard let session, session.activationState == .activated, session.isPaired, session.isWatchAppInstalled,
              let state = makeState() else { return }
        if let lastSent, lastSent.sameContent(as: state) { return }
        guard let data = try? WatchLink.encoder.encode(state) else { return }
        lastSent = state
        try? session.updateApplicationContext([WatchLink.stateKey: data])
        if session.isReachable {
            session.sendMessage([WatchLink.stateKey: data], replyHandler: nil, errorHandler: nil)
        }
    }

    private func makeState() -> WatchState? {
        guard let context = container?.mainContext else { return nil }
        let settings = TrainingSettings.current
        let workout = WorkoutBuilder.activeWorkout(in: context)
        return WatchState(
            sentAt: .now,
            ackSeq: ackSeq,
            unit: settings.unit.rawValue,
            autoRest: settings.autoRest,
            workout: workout.map { makeWorkout($0, settings: settings) },
            routines: makeRoutines(context: context),
            ended: lastEnded,
            acknowledged: handledSeqs.sorted()
        )
    }

    private func makeRoutines(context: ModelContext) -> [WatchRoutine] {
        let routines = (try? context.fetch(FetchDescriptor<Routine>(sortBy: [SortDescriptor(\.order)]))) ?? []
        var recent = FetchDescriptor<Workout>(predicate: #Predicate { $0.endedAt != nil }, sortBy: [SortDescriptor(\.startedAt, order: .reverse)])
        recent.fetchLimit = 30
        let next = RoutineRotation.next(routines: routines, workouts: (try? context.fetch(recent)) ?? [])
        return routines.map { routine in
            WatchRoutine(
                id: Self.id(of: routine),
                name: routine.name,
                isNext: routine.persistentModelID == next?.persistentModelID,
                exerciseCount: routine.orderedItems.count
            )
        }
    }

    private func makeWorkout(_ workout: Workout, settings: TrainingSettings) -> WatchWorkout {
        if historiesWorkoutID != workout.persistentModelID {
            histories = [:]
            historiesWorkoutID = workout.persistentModelID
        }
        let unit = settings.unit
        let entries = workout.orderedExercises
        var letters: [Int: String] = [:]
        for entry in entries {
            guard let group = entry.supersetGroup, letters[group] == nil,
                  entries.filter({ $0.supersetGroup == group }).count > 1 else { continue }
            letters[group] = String(UnicodeScalar(UInt8(65 + letters.count % 26)))
        }
        let restTimer = appState?.restTimer
        return WatchWorkout(
            id: Self.id(of: workout),
            name: workout.name,
            startedAt: workout.startedAt,
            exercises: entries.map { entry in
                makeExercise(entry, letter: entry.supersetGroup.flatMap { letters[$0] }, settings: settings, unit: unit)
            },
            restStartedAt: restTimer?.startDate,
            restEndsAt: restTimer?.endDate,
            restSetID: restTimer?.setID
        )
    }

    private func makeExercise(_ entry: WorkoutExercise, letter: String?, settings: TrainingSettings, unit: WeightUnit) -> WatchExercise {
        let exercise = entry.exercise
        let loadType = exercise?.loadType ?? .weight
        var history: ExerciseHistoryContext?
        if let exercise {
            history = histories[exercise.key] ?? ExerciseHistoryContext.build(for: exercise, before: nil, settings: settings)
            histories[exercise.key] = history
        }
        let sets = entry.orderedSets
        return WatchExercise(
            id: Self.id(of: entry),
            name: exercise?.displayName ?? String(localized: "Exercise"),
            loadLabel: loadType.columnTitle(unit),
            allowsZeroWeight: loadType != .weight,
            advice: history?.recommendation.headline,
            adviceDetail: history?.recommendation.summary(unit: unit),
            stepKg: unit.toKg(exercise.map { settings.step(for: $0) } ?? settings.increment),
            supersetLetter: letter,
            restSeconds: settings.restSeconds(for: exercise),
            restsAfter: WorkoutBuilder.shouldRest(after: entry),
            sets: sets.indices.map { index in
                let item = sets[index]
                let suggestion = SetSuggestions.suggestion(for: index, in: sets, history: history, loadType: loadType)
                return WatchSet(
                    id: Self.id(of: item),
                    label: SetSuggestions.label(for: index, in: sets),
                    isWarmup: item.isWarmup,
                    isCompleted: item.isCompleted,
                    weightKg: item.hasEnteredWeight || item.isCompleted ? item.weightKg : (suggestion.weightKg ?? 0),
                    reps: item.reps > 0 ? item.reps : (suggestion.reps ?? 0),
                    rir: item.rir,
                    previous: SetSuggestions.previousText(for: index, in: sets, history: history, unit: unit)
                )
            },
            smartRest: settings.smartRest
        )
    }

    // MARK: Handling commands

    private func handle(_ command: WatchCommand) {
        if command.kind == .requestState {
            lastSent = nil
            scheduleSync()
            return
        }
        // Commands can arrive twice (live message and queued copy), and out of order.
        var handled = handledSeqs
        guard !handled.contains(command.seq), command.seq > ackSeq - 200 else {
            lastSent = nil
            scheduleSync()
            return
        }
        handled.insert(command.seq)
        handledSeqs = handled
        perform(command.kind, expectedWorkout: command.workoutID)
        ackSeq = max(ackSeq, command.seq)
        scheduleSync()
    }

    private func perform(_ kind: WatchCommand.Kind, expectedWorkout: String?) {
        guard let context = container?.mainContext, let appState else { return }
        let workout = WorkoutBuilder.activeWorkout(in: context)
        if let expectedWorkout {
            guard let workout, Self.id(of: workout) == expectedWorkout else { return }
        }
        switch kind {
        case let .completeSet(setID, weightKg, reps):
            guard let item: SetEntry = model(setID, context), !item.isCompleted else { return }
            item.weightKg = max(0, weightKg)
            item.reps = max(0, reps)
            guard item.reps > 0 else { return }
            WorkoutBuilder.markCompleted(item)
            context.saveReportingErrors()
            appState.setCompleted(item)
        case let .uncompleteSet(setID):
            guard let item: SetEntry = model(setID, context) else { return }
            if appState.restTimer.setID == setID { appState.restTimer.stop() }
            item.isCompleted = false
            item.completedAt = nil
            context.saveReportingErrors()
        case let .setRIR(setID, rir):
            guard let item: SetEntry = model(setID, context) else { return }
            item.rir = rir.map { min(max($0, 0), 5) }
            appState.restTimer.updateRIR(item.rir, for: setID)
            context.saveReportingErrors()
        case let .addSet(exerciseID):
            guard let entry: WorkoutExercise = model(exerciseID, context) else { return }
            WorkoutBuilder.addSet(to: entry, context: context)
            context.saveReportingErrors()
        case let .adjustRest(seconds):
            appState.restTimer.adjust(by: TimeInterval(seconds))
        case .skipRest:
            appState.restTimer.stop()
        case let .startWorkout(routineID):
            if let routineID, let routine: Routine = model(routineID, context) {
                appState.startWorkout(routine: routine, context: context, fromWatch: true)
            } else {
                appState.startWorkout(context: context, fromWatch: true)
            }
        case .finishWorkout:
            guard let workout else { return }
            appState.finish(workout, context: context)
        case .requestState:
            lastSent = nil
        }
    }

    private func handle(_ metrics: WatchMetrics) {
        // Live messages, queued copies and the application context can arrive out of order.
        guard metrics.sentAt >= lastMetricsDate else { return }
        lastMetricsDate = metrics.sentAt
        if metrics.isTracking, let workoutID = metrics.workoutID {
            if trackingWorkoutID != workoutID {
                trackingWorkoutID = workoutID
                // Rest alerts now come from the watch.
                RestNotifier.cancel()
            }
            isWatchTracking = true
        } else if !metrics.isTracking, trackingWorkoutID != nil, metrics.workoutID == nil || metrics.workoutID == trackingWorkoutID {
            trackingWorkoutID = nil
            isWatchTracking = false
        }
        heartRate = metrics.heartRate
        heartRateDate = metrics.heartRate == nil ? nil : metrics.sentAt
    }

    private func receive(_ payload: [String: Any]) {
        if let data = payload[WatchLink.commandKey] as? Data,
           let command = try? WatchLink.decoder.decode(WatchCommand.self, from: data) {
            handle(command)
        }
        if let data = payload[WatchLink.metricsKey] as? Data,
           let metrics = try? WatchLink.decoder.decode(WatchMetrics.self, from: data) {
            handle(metrics)
        }
    }

    private func updateWatchStatus() {
        guard let session else { return }
        isPaired = session.isPaired
        isWatchAppInstalled = session.isWatchAppInstalled
    }

    // MARK: Identifiers

    /// A model's identifier as text (SwiftData identifiers are Codable).
    /// A stable string for a model: the watch compares these, so the same model must always
    /// give the same string (hence the sorted keys).
    static func id(of model: some PersistentModel) -> String {
        (try? idEncoder.encode(model.persistentModelID))?.base64EncodedString() ?? ""
    }

    private static let idEncoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return encoder
    }()

    private func model<T: PersistentModel>(_ id: String, _ context: ModelContext) -> T? {
        guard let data = Data(base64Encoded: id),
              let identifier = try? JSONDecoder().decode(PersistentIdentifier.self, from: data) else { return nil }
        return context.model(for: identifier) as? T
    }
}

// MARK: - WCSessionDelegate

extension WatchBridge: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        Task { @MainActor in
            self.updateWatchStatus()
            self.lastSent = nil
            self.sync()
        }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        // The user switched to another watch: connect to the new one.
        session.activate()
    }

    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in
            self.updateWatchStatus()
            self.lastSent = nil
            self.scheduleSync()
        }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        guard session.isReachable else { return }
        Task { @MainActor in
            self.lastSent = nil
            self.scheduleSync()
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        let payload = Self.copyData(message)
        Task { @MainActor in self.receive(payload) }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any], replyHandler: @escaping ([String: Any]) -> Void) {
        let payload = Self.copyData(message)
        Task { @MainActor in
            self.receive(payload)
            replyHandler([:])
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        let payload = Self.copyData(applicationContext)
        Task { @MainActor in self.receive(payload) }
    }

    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        let payload = Self.copyData(userInfo)
        Task { @MainActor in self.receive(payload) }
    }

    /// Keeps only the `Data` values (Sendable) to hand over to the main actor.
    private nonisolated static func copyData(_ dictionary: [String: Any]) -> [String: Data] {
        dictionary.compactMapValues { $0 as? Data }
    }
}

// MARK: - Heart rate on the workout screen

/// "♥ 128" while the watch sends heart rate; nothing otherwise.
struct WatchHeartRateLabel: View {
    private let bridge = WatchBridge.shared

    var body: some View {
        TimelineView(.periodic(from: .now, by: 10)) { context in
            if let bpm = bridge.heartRate, let date = bridge.heartRateDate, context.date.timeIntervalSince(date) < 30 {
                HStack(spacing: 3) {
                    Image(systemName: "heart.fill")
                        .foregroundStyle(.red)
                        .imageScale(.small)
                    Text(bpm.formatted(.number.precision(.fractionLength(0))))
                        .monospacedDigit()
                }
                .fixedSize()
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("Heart rate \(Int(bpm.rounded())) beats per minute"))
            }
        }
    }
}
