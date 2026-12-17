import Foundation
import WatchConnectivity
import WatchKit

/// The watch's side of the connection to the iPhone (see `Shared/WatchLink.swift`).
///
/// Holds the latest workout state from the phone, sends what the user does as numbered
/// commands, shows their effect at once (until the phone confirms), runs the rest-over
/// haptic, and starts and ends the workout session that measures heart rate.
@MainActor
@Observable
final class WatchStore: NSObject {
    static let shared = WatchStore()

    /// The latest state from the phone (kept across launches).
    private(set) var state: WatchState?
    /// Commands sent but not yet confirmed by the phone.
    private(set) var pending: [WatchCommand] = []
    private(set) var isReachable = false
    /// A set the user picked from the exercise list (otherwise the next set in order).
    var selectedSetID: String?
    /// The set just checked off, to ask for reps in reserve during the rest.
    private(set) var lastCompletedSetID: String?
    /// Page of the workout screen: 0 controls, 1 current set, 2 exercises.
    var page = 1
    /// Changes when a rest ends, so views showing the countdown refresh.
    private(set) var restEndedCount = 0

    @ObservationIgnored private var restTask: Task<Void, Never>?
    @ObservationIgnored private var scheduledRestEnd: Date?
    @ObservationIgnored private var lastMetricsSent: Date = .distantPast
    @ObservationIgnored private var lastTrackingSent: Bool?
    @ObservationIgnored private var session: WCSession? { WCSession.isSupported() ? WCSession.default : nil }

    private static let stateKey = "watch.state"
    private static let seqKey = "watch.seq"

    private var nextSeq: Int {
        get { UserDefaults.standard.integer(forKey: Self.seqKey) }
        set { UserDefaults.standard.set(newValue, forKey: Self.seqKey) }
    }

    override init() {
        super.init()
        if let data = UserDefaults.standard.data(forKey: "watch.pending"),
           let queued = try? WatchLink.decoder.decode([WatchCommand].self, from: data) {
            pending = queued
        }
        if let data = UserDefaults.standard.data(forKey: Self.stateKey) {
            state = try? WatchLink.decoder.decode(WatchState.self, from: data)
        }
    }

    func activate() {
        WorkoutSession.shared.onChange = { [weak self] in self?.sendMetrics() }
        guard let session, session.delegate == nil else { return }
        session.delegate = self
        session.activate()
    }

    // MARK: What the views show

    var isPounds: Bool { state?.isPounds ?? false }
    var unitSymbol: String { state?.unit ?? "kg" }

    /// The workout in progress with unconfirmed changes applied; nil once "End" was tapped.
    var workout: WatchWorkout? {
        guard var workout = state?.workout else { return nil }
        let autoRest = state?.autoRest ?? true
        for command in pending where command.workoutID == nil || command.workoutID == workout.id {
            if command.kind == .finishWorkout { return nil }
            workout = workout.applying(command.kind, autoRest: autoRest, now: commandTimes[command.seq] ?? .now)
        }
        return workout
    }

    /// True between tapping a routine and the phone sending the new workout.
    var isStarting: Bool {
        pending.contains { if case .startWorkout = $0.kind { true } else { false } }
    }

    /// The set to do now.
    func currentPosition(in workout: WatchWorkout) -> WatchPosition? {
        if let selectedSetID, let position = workout.position(ofSet: selectedSetID),
           !workout.exercises[position.exerciseIndex].sets[position.setIndex].isCompleted {
            return position
        }
        return workout.nextPosition()
    }

    // MARK: Actions

    func completeSet(_ set: WatchSet, weightKg: Double, reps: Int) {
        selectedSetID = nil
        lastCompletedSetID = set.id
        send(.completeSet(setID: set.id, weightKg: weightKg, reps: reps))
        WKInterfaceDevice.current().play(.success)
    }

    func uncompleteSet(_ set: WatchSet) { send(.uncompleteSet(setID: set.id)) }
    func setRIR(_ rir: Int?, for setID: String) { send(.setRIR(setID: setID, rir: rir)) }
    func addSet(to exercise: WatchExercise) { send(.addSet(exerciseID: exercise.id)) }
    func adjustRest(by seconds: Int) { send(.adjustRest(seconds: seconds)) }

    func skipRest() {
        send(.skipRest)
        lastCompletedSetID = nil
    }

    func startWorkout(routineID: String?) {
        page = 1
        send(.startWorkout(routineID: routineID))
    }

    /// Ends the workout: the phone saves it, the watch saves its Health workout at once.
    func finishWorkout() {
        let current = workout
        send(.finishWorkout)
        selectedSetID = nil
        lastCompletedSetID = nil
        Task {
            await WorkoutSession.shared.end(save: current?.hasCompletedSets ?? false, name: current?.name)
        }
    }

    func requestState() { send(.requestState) }

    // MARK: Sending

    /// When each pending command was made (for the rest timer it may start).
    @ObservationIgnored private var commandTimes: [Int: Date] = [:]

    private func send(_ kind: WatchCommand.Kind) {
        nextSeq += 1
        var command = WatchCommand(seq: nextSeq, kind: kind)
        if case .startWorkout = kind { command.workoutID = nil }
        else { command.workoutID = state?.workout?.id }
        if kind != .requestState {
            commandTimes[command.seq] = .now
            pending.append(command)
            persistPending()
            scheduleRestAlarm()
            // Never send finish ahead of the set it belongs to.
            guard pending.count == 1 else { return }
        }
        deliver(command)
    }

    private func persistPending() {
        UserDefaults.standard.set(try? WatchLink.encoder.encode(pending), forKey: "watch.pending")
    }

    private func deliver(_ command: WatchCommand) {
        guard let data = try? WatchLink.encoder.encode(command) else { return }
        transmit([WatchLink.commandKey: data], reliably: true)
    }

    /// Live message when the phone is reachable; otherwise (or if that fails) queued for delivery.
    private func transmit(_ payload: [String: Any], reliably: Bool) {
        guard let session, session.activationState == .activated else { return }
        if session.isReachable {
            session.sendMessage(payload, replyHandler: nil) { _ in
                if reliably { session.transferUserInfo(payload) }
            }
        } else if reliably {
            session.transferUserInfo(payload)
        }
    }

    /// Heart rate and calories for the phone, at most every 5 seconds.
    private func sendMetrics() {
        reconcileAfterSessionChange()
        let workoutSession = WorkoutSession.shared
        let trackingChanged = lastTrackingSent != workoutSession.isRunning
        guard trackingChanged || Date.now.timeIntervalSince(lastMetricsSent) >= 5 else { return }
        let metrics = WatchMetrics(
            workoutID: workoutSession.workoutID ?? state?.workout?.id,
            isTracking: workoutSession.isRunning,
            heartRate: workoutSession.heartRate,
            activeKcal: workoutSession.activeKcal,
            sentAt: .now
        )
        guard let data = try? WatchLink.encoder.encode(metrics), let session, session.activationState == .activated else { return }
        lastMetricsSent = .now
        lastTrackingSent = workoutSession.isRunning
        let payload = [WatchLink.metricsKey: data]
        // Starting and stopping matter (the phone then leaves saving to Health to the watch),
        // so those are also queued. Heart rate only needs to be current: when the phone isn't
        // reachable live, it goes in the application context, which keeps just the latest value.
        if trackingChanged { session.transferUserInfo(payload) }
        if session.isReachable {
            session.sendMessage(payload, replyHandler: nil) { _ in
                try? session.updateApplicationContext(payload)
            }
        } else {
            try? session.updateApplicationContext(payload)
        }
    }

    // MARK: Receiving

    private func receive(_ newState: WatchState) {
        if let state, newState.sentAt < state.sentAt { return }
        state = newState
        nextSeq = max(nextSeq, newState.ackSeq)
        if let first = pending.first, newState.confirms(first.seq) {
            pending.removeFirst()
            commandTimes.removeValue(forKey: first.seq)
            persistPending()
            if let next = pending.first { deliver(next) }
        }
        if let data = try? WatchLink.encoder.encode(newState) {
            UserDefaults.standard.set(data, forKey: Self.stateKey)
        }
        if newState.workout == nil {
            selectedSetID = nil
            lastCompletedSetID = nil
        }
        scheduleRestAlarm()
        Task { await reconcileSession() }
    }

    // MARK: Workout session

    /// Starts heart-rate tracking for the phone's workout, and ends it when that workout ends.
    func reconcileSession() async {
        let workoutSession = WorkoutSession.shared
        guard let state else { return }
        if let ended = state.ended, workoutSession.isRunning, workoutSession.workoutID == ended.workoutID {
            await workoutSession.end(save: ended.kept, name: nil)
            return
        }
        if let workout = state.workout, !pending.contains(where: { $0.kind == .finishWorkout }) {
            if workoutSession.isRunning, let id = workoutSession.workoutID, id != workout.id {
                await workoutSession.end(save: true, name: nil)
            }
            await workoutSession.start(workoutID: workout.id, startDate: workout.startedAt)
        } else if state.workout == nil, workoutSession.isRunning, workoutSession.workoutID != nil {
            // The phone has no workout in progress any more (e.g. it was finished there).
            await workoutSession.end(save: true, name: nil)
        }
    }

    private func reconcileAfterSessionChange() {
        let workoutSession = WorkoutSession.shared
        if workoutSession.isRunning, workoutSession.workoutID == nil, let id = state?.workout?.id {
            workoutSession.adopt(id)
        }
    }

    // MARK: Rest timer

    /// Taps the wrist when the rest is over (the app keeps running during a workout session).
    private func scheduleRestAlarm() {
        let end = workout?.restEndsAt
        guard end != scheduledRestEnd else { return }
        scheduledRestEnd = end
        restTask?.cancel()
        guard let end, end > .now else { return }
        restTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(max(0, end.timeIntervalSinceNow) * 1_000_000_000))
            guard !Task.isCancelled, let self else { return }
            WKInterfaceDevice.current().play(.notification)
            self.lastCompletedSetID = nil
            self.restEndedCount += 1
        }
    }

    private func updateReachability() {
        isReachable = session?.isReachable ?? false
    }
}

// MARK: - WCSessionDelegate

extension WatchStore: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        let context = session.receivedApplicationContext[WatchLink.stateKey] as? Data
        Task { @MainActor in
            self.updateReachability()
            if let context, let state = try? WatchLink.decoder.decode(WatchState.self, from: context) {
                self.receive(state)
            }
            self.requestState()
            if let first = self.pending.first { self.deliver(first) }
        }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        Task { @MainActor in
            self.updateReachability()
            if session.isReachable {
                self.requestState()
                if let first = self.pending.first { self.deliver(first) }
            }
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        guard let data = applicationContext[WatchLink.stateKey] as? Data else { return }
        Task { @MainActor in
            if let state = try? WatchLink.decoder.decode(WatchState.self, from: data) { self.receive(state) }
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        guard let data = message[WatchLink.stateKey] as? Data else { return }
        Task { @MainActor in
            if let state = try? WatchLink.decoder.decode(WatchState.self, from: data) { self.receive(state) }
        }
    }
}
