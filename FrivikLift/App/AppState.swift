import SwiftUI
import SwiftData

enum AppTab: Hashable {
    case train, history, exercises, progress, settings
}

/// App-wide state: selected tab, the workout shown full screen, and the rest timer
/// (kept here so it keeps running while the workout screen is minimized).
/// Created once by `FrivikLiftApp`, so the Apple Watch can drive a workout even when
/// the phone app was woken in the background and has no window.
@MainActor
@Observable
final class AppState {
    var tab: AppTab = .train
    var presentedWorkout: Workout?
    var summary: Workout?
    var afterDismissal: Workout?
    let restTimer = RestTimer()

    /// Starts a new workout (optionally copying the exercises of `template`).
    /// If a workout is already in progress, that one is resumed instead.
    @discardableResult
    func startWorkout(from template: Workout? = nil, context: ModelContext, fromWatch: Bool = false) -> Workout {
        if let active = WorkoutBuilder.activeWorkout(in: context) {
            show(active, fromWatch: fromWatch)
            return active
        }
        let workout = WorkoutBuilder.newWorkout(from: template, context: context)
        show(workout, fromWatch: fromWatch)
        WatchBridge.shared.workoutStarted(fromWatch: fromWatch)
        return workout
    }

    /// Starts a workout from a routine (or resumes the one in progress).
    @discardableResult
    func startWorkout(routine: Routine, context: ModelContext, fromWatch: Bool = false) -> Workout {
        if let active = WorkoutBuilder.activeWorkout(in: context) {
            show(active, fromWatch: fromWatch)
            return active
        }
        let workout = WorkoutBuilder.newWorkout(from: routine, context: context)
        show(workout, fromWatch: fromWatch)
        WatchBridge.shared.workoutStarted(fromWatch: fromWatch)
        return workout
    }

    private func show(_ workout: Workout, fromWatch: Bool) {
        tab = .train
        presentedWorkout = workout
    }

    /// After a set is checked off (on the phone or the watch): start the rest timer,
    /// except between the exercises of a superset.
    func setCompleted(_ item: SetEntry) {
        let settings = TrainingSettings.current
        guard settings.autoRest, let entry = item.workoutExercise else { restTimer.stop(); return }
        guard item.isWarmup || WorkoutBuilder.shouldRest(after: entry) else {
            restTimer.stop()
            return
        }
        let seconds = item.isWarmup ? 60 : settings.restSeconds(for: entry.exercise)
        let next = entry.workout?.nextExercise(after: entry)
        let result = entry.orderedSets.firstIndex(of: item).flatMap {
            entry.setDescription(at: $0, history: nil, unit: settings.unit)
        }
        let label = [entry.exercise?.displayName, result].compactMap { $0 }.joined(separator: " · ")
        restTimer.start(seconds: seconds, title: next?.exercise?.displayName ?? nextUpTitle(after: entry),
                        setID: WatchBridge.id(of: item), smart: settings.smartRest && !item.isWarmup, rir: item.rir, result: label)
    }

    /// What comes after the rest: the exercises of the superset, or this one.
    private func nextUpTitle(after entry: WorkoutExercise) -> String {
        let members = WorkoutBuilder.supersetMembers(of: entry)
        let names = members.compactMap { $0.exercise?.displayName }
        return names.count > 1 ? names.joined(separator: " + ") : (entry.exercise?.displayName ?? entry.workout?.name ?? "")
    }

    /// Finishes a workout in progress: removes unchecked sets and saves it. A workout with
    /// nothing checked off is discarded. Returns false if discarded or saving failed.
    @discardableResult
    func finish(_ workout: Workout, context: ModelContext) -> Bool {
        guard context.saveReportingErrors() else { return false }
        WorkoutBuilder.cleanUp(workout, autoComplete: false, context: context)
        guard !workout.allExercises.isEmpty else {
            discard(workout, context: context)
            return false
        }
        if workout.endedAt == nil {
            workout.endedAt = .now
        }
        // A workout tracked on Apple Watch is saved to Health by the watch,
        // with heart rate and calories; don't save a second copy from the phone.
        if WatchBridge.shared.isTracking(workout) {
            workout.savedToHealth = true
        }
        guard context.saveReportingErrors() else {
            // The pre-cleanup save above preserves unchecked sets for another attempt.
            context.rollback()
            return false
        }
        restTimer.stop()
        HealthService.shared.saveIfEnabled(workout, context: context)
        if presentedWorkout?.persistentModelID == workout.persistentModelID {
            afterDismissal = workout
            presentedWorkout = nil
        } else {
            summary = workout
        }
        WatchBridge.shared.workoutEnded(workout, kept: true)
        return true
    }

    /// Deletes a workout in progress.
    func discard(_ workout: Workout, context: ModelContext) {
        restTimer.stop()
        WatchBridge.shared.workoutEnded(workout, kept: false)
        if presentedWorkout?.persistentModelID == workout.persistentModelID {
            presentedWorkout = nil
        }
        // Delete after the workout screen has gone so no view reads a deleted model.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [container = context.container] in
            withExtendedLifetime(container) {
                context.delete(workout)
                context.saveReportingErrors()
            }
            WatchBridge.shared.scheduleSync()
        }
    }
}
