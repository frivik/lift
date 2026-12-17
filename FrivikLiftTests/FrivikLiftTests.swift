import XCTest
import SwiftUI
import SwiftData
@testable import FrivikLift

@MainActor
final class FrivikLiftTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext { container.mainContext }

    override func setUp() async throws {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        container = try ModelContainer(for: Schema(FrivikLiftSchema.models), configurations: [configuration])
    }

    override func tearDown() async throws {
        container = nil
    }

    // MARK: Helpers

    private func settings(bodyWeight: Double? = 80) -> TrainingSettings {
        var steps: [StepCategory: Double] = [:]
        for category in StepCategory.allCases { steps[category] = category.defaultStep(.kg) }
        return TrainingSettings(
            unit: .kg, steps: steps, restCompound: 150, restIsolation: 90, autoRest: true,
            compoundRange: 6...10, isolationRange: 10...15, bodyWeightKg: bodyWeight
        )
    }

    private func exercise(_ name: String = "Bench", equipment: Equipment = .barbell, load: LoadType = .weight,
                          share: Double? = nil, range: ClosedRange<Int> = 6...10) -> Exercise {
        let exercise = Exercise(key: ExerciseCatalog.slug(name) + "-\(UUID().uuidString.prefix(4))", name: name, muscle: .chest,
                                secondary: [], equipment: equipment, mechanic: .compound, isCustom: true)
        context.insert(exercise)
        exercise.loadType = load
        exercise.bodyweightFactor = share
        exercise.repMinOverride = range.lowerBound
        exercise.repMaxOverride = range.upperBound
        return exercise
    }

    /// Logs a finished session; each set is (entered kg, reps, rir).
    @discardableResult
    private func log(_ exercise: Exercise, daysAgo: Int, sets: [(Double, Int, Int?)], bodyWeight: Double? = 80, routine: Routine? = nil) -> Workout {
        let start = Calendar.current.date(byAdding: .day, value: -daysAgo, to: .now)!
        let workout = Workout(name: "W", startedAt: start)
        context.insert(workout)
        workout.endedAt = start.addingTimeInterval(3600)
        workout.routine = routine
        let entry = WorkoutBuilder.addExercise(exercise, to: workout, setCount: sets.count, context: context)
        for (item, value) in zip(entry.orderedSets, sets) {
            item.weightKg = value.0
            item.reps = value.1
            item.rir = value.2
            item.isCompleted = true
            item.bodyWeightKg = exercise.loadType == .weight ? nil : bodyWeight
        }
        return workout
    }

    private func recommend(_ exercise: Exercise, bodyWeight: Double? = 80) -> Recommendation {
        ProgressionEngine.recommend(for: exercise, sessions: ProgressionEngine.sessions(for: exercise), settings: settings(bodyWeight: bodyWeight))
    }

    // MARK: 1RM and formatting

    func testMixedLoadsPreserveBackoff() {
        let bench = exercise()
        log(bench, daysAgo: 1, sets: [(80,10,4),(75,8,2),(70,6,1)])
        XCTAssertEqual(recommend(bench).kind, .hold)
        XCTAssertNil(recommend(bench).targetWeightKg)
        let workout = WorkoutBuilder.newWorkout(from: nil as Workout?, context: context)
        let entry = WorkoutBuilder.addExercise(bench, to: workout, setCount: 3, context: context)
        let history = ExerciseHistoryContext.build(for: bench, before: nil, settings: .current)
        entry.orderedSets[0].weightKg = 80
        entry.orderedSets[0].isCompleted = true
        let suggestion = SetSuggestions.suggestion(for: 1, in: entry.orderedSets, history: history, loadType: .weight)
        XCTAssertEqual(suggestion.weightKg, 75)
        XCTAssertEqual(suggestion.reps, 8)
    }

    func testOutOfOrderAcknowledgment() {
        let state = WatchState(sentAt: .now, ackSeq: 5, unit: "kg", autoRest: true,
                               workout: nil, routines: [], ended: nil, acknowledged: [3,5])
        XCTAssertFalse(state.confirms(4))
        XCTAssertTrue(state.confirms(5))
    }

    func testStarterPlansCanBeInstalledTwice() throws {
        ExerciseSeeder.seed(into: context)
        for plan in StarterPlan.plans {
            try plan.install(in: context)
            try plan.install(in: context)
        }
        let routines = try context.fetch(FetchDescriptor<Routine>())
        XCTAssertEqual(routines.count, 7)
        XCTAssertTrue(routines.allSatisfy { $0.orderedItems.count >= 3 })
    }

    func testWeeklyHistoryExcludesLaterSessions() {
        let bench = exercise()
        let early = log(bench, daysAgo: 9, sets: [(60, 8, 2)])
        let late = log(bench, daysAgo: 1, sets: [(60, 9, 2)])
        let values = TrainingAnalytics.weeklyHardSets([early, late], now: early.startedAt.addingTimeInterval(3600))
        XCTAssertEqual(values[.chest], 1)
    }

    func testSleepClipsAndMergesOverlappingSources() {
        let start = Date.now
        func interval(_ a: Double, _ b: Double) -> DateInterval {
            DateInterval(start: start.addingTimeInterval(a), end: start.addingTimeInterval(b))
        }
        let samples = [interval(20, 50), interval(-10, 30), interval(70, 120)]
        XCTAssertEqual(RecoverySnapshot.sleepDuration(samples, in: interval(0, 100)), 80)
    }

    func testRIRComparesMatchingWorkingSetsOnly() throws {
        let bench = exercise()
        log(bench, daysAgo: 12, sets: [(60, 10, 0), (55, 10, 3)])
        log(bench, daysAgo: 10, sets: [(65, 10, 4), (60, 10, 1)])
        log(bench, daysAgo: 8, sets: [(60, 8, 1)])
        log(bench, daysAgo: 6, sets: [(60, 10, nil)])
        let recent = log(bench, daysAgo: 2, sets: [(30, 8, 4), (60, 10, 2)])
        recent.orderedExercises.first?.orderedSets.first?.isWarmup = true
        let tracks = RIRTrack.series(ProgressionEngine.sessions(for: bench))
        XCTAssertEqual(tracks.count, 1)
        XCTAssertEqual(try XCTUnwrap(tracks.first).points.map(\.rir), [0, 2])
        XCTAssertEqual(RIRTrack.label(5), "5+")
    }

    func testRIRRequiresMatchingBodyWeight() {
        let dips = exercise("Dip", equipment: .bodyweight, load: .bodyweight, share: 1)
        for (index, weight) in [nil, nil, 80.0, 82.0].enumerated() {
            log(dips, daysAgo: index + 2, sets: [(0, 8, 2)], bodyWeight: weight)
        }
        XCTAssertTrue(RIRTrack.series(ProgressionEngine.sessions(for: dips)).isEmpty)
        log(dips, daysAgo: 1, sets: [(0, 8, 3)], bodyWeight: 80)
        XCTAssertEqual(RIRTrack.series(ProgressionEngine.sessions(for: dips)).first?.points.map(\.rir), [2,3])
    }

    func testPagerFollowsSupersetAndReturnsToSkippedExercise() throws {
        let active = WorkoutBuilder.newWorkout(from: nil as Workout?, context: context)
        let skipped = WorkoutBuilder.addExercise(exercise(), to: active, setCount: 1, context: context)
        let a = WorkoutBuilder.addExercise(exercise(), to: active, setCount: 2, context: context)
        let b = WorkoutBuilder.addExercise(exercise(), to: active, setCount: 2, context: context)
        WorkoutBuilder.supersetWithNext(a, in: active)
        try context.save()
        for (entry, next) in [(a,b), (b,a), (a,b), (b,skipped)] {
            let item = try XCTUnwrap(entry.nextOpenSet)
            item.isCompleted = true
            XCTAssertEqual(active.nextExercise(after: entry), next)
        }
        skipped.nextOpenSet?.isCompleted = true
        XCTAssertNil(active.nextExercise(after: skipped))
    }

    func testRestModesAndExistingPreferences() throws {
        let suite = "FrivikLiftTest-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let bench = exercise()
        let curl = exercise("Curl")
        curl.mechanic = .isolation
        let fresh = TrainingSettings.load(from: defaults)
        XCTAssertEqual(fresh.restSeconds(for: bench), 120)
        XCTAssertEqual(fresh.restSeconds(for: curl), 75)
        XCTAssertFalse(fresh.smartRest)
        defaults.set(165, forKey: SettingsKey.restCompound)
        XCTAssertEqual(TrainingSettings.load(from: defaults).restSeconds(for: bench), 165)
        for (mode, compound, isolation) in [(RestMode.efficient,90,60), (.muscle,120,75), (.strength,180,120)] {
            mode.apply(to: defaults)
            let prefs = TrainingSettings.load(from: defaults)
            XCTAssertEqual(prefs.restSeconds(for: bench), compound)
            XCTAssertEqual(prefs.restSeconds(for: curl), isolation)
            bench.restOverride = 195
            XCTAssertEqual(prefs.restSeconds(for: bench), 195)
            bench.restOverride = nil
        }
    }

    func testSmartRIRStepsLimitsAndWarmups() {
        let ratings: [Int?] = [nil,0,1,2,3,4,5]
        XCTAssertEqual(ratings.map { RestDuration.seconds(base: 120, smart: true, rir: $0) },
                       [120,150,135,120,105,90,90])
        XCTAssertEqual(RestDuration.seconds(base: 75, smart: false, rir: 0), 75)
        XCTAssertEqual(RestDuration.seconds(base: 180, smart: true, rir: 0, warmup: true), 60)
        XCTAssertEqual(RestDuration.seconds(base: 30, smart: true, rir: 4), 30)
        XCTAssertEqual(RestDuration.seconds(base: 585, smart: true, rir: 0), 600)
    }

    func testRestSuggestionRequiresComparableSets() {
        func sample(_ reps: Int, _ kg: Double = 60) -> SetSnapshot {
            SetSnapshot(weightKg: kg, reps: reps, rir: nil)
        }
        XCTAssertTrue(RestPlan.suggestLongerRest([sample(10), sample(7), sample(5)]))
        XCTAssertFalse(RestPlan.suggestLongerRest([sample(10), sample(9), sample(8)]))
        XCTAssertFalse(RestPlan.suggestLongerRest([sample(10), sample(7, 65), sample(5)]))
        XCTAssertFalse(RestPlan.suggestLongerRest([sample(10), sample(5)]))
    }

    func testWatchRIRAdjustsRunningTimerOnlyOnce() {
        let now = Date()
        var entry = watchExercise("bench", sets: [watchSet("a"), watchSet("b")])
        entry.smartRest = true
        entry.restSeconds = 120
        var state = watchWorkout([entry])
        func send(_ command: WatchCommand.Kind) {
            state = state.applying(command, autoRest: true, now: now)
        }
        send(.completeSet(setID: "a", weightKg: 50, reps: 8))
        send(.adjustRest(seconds: 15))
        send(.setRIR(setID: "a", rir: 0))
        send(.setRIR(setID: "a", rir: 0))
        XCTAssertEqual(state.restEndsAt, now.addingTimeInterval(165))
        send(.setRIR(setID: "a", rir: 4))
        XCTAssertEqual(state.restEndsAt, now.addingTimeInterval(105))
        send(.setRIR(setID: "a", rir: nil))
        XCTAssertEqual(state.restEndsAt, now.addingTimeInterval(135))
        send(.completeSet(setID: "b", weightKg: 50, reps: 8))
        send(.setRIR(setID: "a", rir: 1))
        XCTAssertEqual(state.restEndsAt, now.addingTimeInterval(120))
        send(.uncompleteSet(setID: "b"))
        XCTAssertNil(state.restEndsAt)
    }

    func testTrainingScreensRender() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true }
        ExerciseSeeder.seed(into: context)
        let bench = try XCTUnwrap(context.fetch(FetchDescriptor<Exercise>()).first { $0.key == "barbell-bench-press" })
        log(bench, daysAgo: 15, sets: [(60, 10, 0), (55, 10, 2)])
        log(bench, daysAgo: 8, sets: [(60, 10, 1), (55, 10, 2)])
        let workout = log(bench, daysAgo: 1, sets: [(60, 10, 2), (60, 10, 2)])
        workout.name = BodyRegion.push.name
        try StarterPlan.plans[0].install(in: context)
        let active = WorkoutBuilder.newWorkout(from: workout, context: context)
        let row = try XCTUnwrap(context.fetch(FetchDescriptor<Exercise>()).first { $0.key == "seated-cable-row" })
        let second = WorkoutBuilder.addExercise(row, to: active, setCount: 2, context: context)
        try context.save()
        let views: [(String, AnyView)] = [
            ("Rest", AnyView(RestBreak(start: Date.now.addingTimeInterval(-15), end: Date.now.addingTimeInterval(120),
                                      result: bench.displayName + " · 62,5 kg × 7", next: bench.displayName + "\n62,5 kg × 6",
                                      base: 120, adjustment: 15, rating: 1, adjust: { _ in }, skip: {}, minimize: {}, finish: {}))),
            ("Modes", AnyView(Form { RestPreferences() })),
            ("CustomRest", AnyView(Form { ExerciseRestControl(exercise: bench) })),
            ("Active", AnyView(ActiveWorkoutView(workout: active))),
            ("Superset", AnyView(ActiveWorkoutView(workout: active))),
            ("Overview", AnyView(WorkoutOverview(workout: active, unit: .kg, histories: [bench.key: .build(for: bench, before: nil, settings: .current)], select: { _ in }, add: {}))),
            ("Reserve", AnyView(RIRHistory(sessions: ProgressionEngine.sessions(for: bench), unit: .kg).padding().frame(maxHeight: .infinity, alignment: .top).background(Color(uiColor: .systemGroupedBackground)))),
            ("Train", AnyView(TrainView())), ("Progress", AnyView(ProgressDashboardView())),
            ("Summary", AnyView(WorkoutSummary(workout: workout))), ("Plans", AnyView(StarterPlans()))
        ]
        for (name, view) in views {
            if name == "Superset" {
                let first = try XCTUnwrap(active.orderedExercises.first)
                WorkoutBuilder.supersetWithNext(first, in: active)
                let set = try XCTUnwrap(active.currentSet)
                set.weightKg = 62.5
                set.reps = 7
                WorkoutBuilder.markCompleted(set)
                XCTAssertEqual(active.currentSet?.workoutExercise, second)
            }
            let host = UIHostingController(rootView: view.modelContainer(container)
                .environment(AppState()).tint(Theme.accent))
            window.rootViewController = host
            window.isHidden = false
            try await Task.sleep(for: .milliseconds(1000))
            let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
                XCTAssertTrue(window.drawHierarchy(in: window.bounds, afterScreenUpdates: true))
            }
            let capture = XCTAttachment(image: image)
            capture.name = name
            capture.lifetime = .keepAlways
            add(capture)
        }
    }

    func testEpley() {
        XCTAssertEqual(OneRepMax.estimate(weight: 100, reps: 1), 100)
        XCTAssertEqual(OneRepMax.estimate(weight: 80, reps: 10), 80 * (1 + 10.0 / 30), accuracy: 0.0001)
        XCTAssertEqual(OneRepMax.estimate(weight: 0, reps: 5), 0)
    }

    func testSetFormatting() {
        XCTAssertEqual(Fmt.set(SetSnapshot(weightKg: 0, reps: 8, rir: nil, loadType: .bodyweight), .kg), String(localized: "\(8) reps"))
        XCTAssertTrue(Fmt.set(SetSnapshot(weightKg: 10, reps: 8, rir: nil, loadType: .bodyweight), .kg).hasPrefix("+"))
        XCTAssertTrue(Fmt.set(SetSnapshot(weightKg: 20, reps: 8, rir: nil, loadType: .assisted), .kg).hasPrefix("−"))
    }

    // MARK: Weighted progression

    func testTopOfRangeIncreasesWeight() {
        let bench = exercise()
        log(bench, daysAgo: 2, sets: [(60, 10, 2), (60, 10, 2), (60, 10, 1)])
        let rec = recommend(bench)
        XCTAssertEqual(rec.kind, .increaseLoad)
        XCTAssertEqual(rec.targetWeightKg ?? 0, 62.5, accuracy: 0.001)
    }

    func testFailureAtTopTakesSmallestStep() {
        let squat = exercise("Squat")
        log(squat, daysAgo: 2, sets: [(200, 10, 0), (200, 10, 0)])
        // 2.5 % of 200 would be 5 kg; after sets to failure the jump is one step.
        XCTAssertEqual(recommend(squat).targetWeightKg ?? 0, 202.5, accuracy: 0.001)
    }

    func testEasySetsTakeBiggerStep() {
        let squat = exercise("Squat")
        log(squat, daysAgo: 2, sets: [(100, 10, 3), (100, 10, 3)])
        XCTAssertEqual(recommend(squat).targetWeightKg ?? 0, 105, accuracy: 0.001)
    }

    func testWithinRangeAddsReps() {
        let bench = exercise()
        log(bench, daysAgo: 2, sets: [(60, 8, 1), (60, 7, 1)])
        let rec = recommend(bench)
        XCTAssertEqual(rec.kind, .addReps)
        XCTAssertEqual(rec.repStep, 1)
        XCTAssertEqual(rec.suggestedReps(previous: 8), 9)
    }

    func testEasyWithinRangeAddsTwoReps() {
        let bench = exercise()
        log(bench, daysAgo: 2, sets: [(60, 7, 3), (60, 7, 3)])
        let rec = recommend(bench)
        XCTAssertEqual(rec.kind, .addReps)
        XCTAssertEqual(rec.suggestedReps(previous: 7), 9)
    }

    func testVeryEasyWithinRangeIncreasesEarly() {
        let bench = exercise()
        log(bench, daysAgo: 2, sets: [(60, 8, 5), (60, 8, 4)])
        XCTAssertEqual(recommend(bench).kind, .increaseLoad)
    }

    func testMissingRangeTwiceReducesWeight() {
        let bench = exercise()
        log(bench, daysAgo: 4, sets: [(80, 5, 0), (80, 4, 0)])
        log(bench, daysAgo: 2, sets: [(80, 5, 0), (80, 4, 0)])
        let rec = recommend(bench)
        XCTAssertEqual(rec.kind, .reduceLoad)
        XCTAssertEqual(rec.targetWeightKg ?? 0, 75, accuracy: 0.001)
    }

    func testPlateauDeloads() {
        let squat = exercise("Squat")
        log(squat, daysAgo: 6, sets: [(80, 8, 1), (80, 7, 1)])
        log(squat, daysAgo: 4, sets: [(80, 8, 1), (80, 7, 1)])
        log(squat, daysAgo: 2, sets: [(80, 8, 1), (80, 7, 1)])
        let rec = recommend(squat)
        XCTAssertEqual(rec.kind, .deload)
        XCTAssertEqual(rec.targetWeightKg ?? 0, 72.5, accuracy: 0.001)
    }

    func testDumbbellStep() {
        let press = exercise("DB Press", equipment: .dumbbell)
        log(press, daysAgo: 2, sets: [(30, 10, 2), (30, 10, 2)])
        XCTAssertEqual(recommend(press).targetWeightKg ?? 0, 32, accuracy: 0.001)
    }

    func testPerExerciseStepOverride() {
        let press = exercise("Machine", equipment: .machine)
        press.weightStepKg = 7
        log(press, daysAgo: 2, sets: [(70, 10, 2), (70, 10, 2)])
        XCTAssertEqual(recommend(press).targetWeightKg ?? 0, 77, accuracy: 0.001)
    }

    // MARK: Bodyweight and assisted

    func testBodyweightLoadIncludesBodyWeight() {
        let pullUp = exercise("Pull-Up", equipment: .bodyweight, load: .bodyweight, share: 0.95, range: 6...12)
        XCTAssertEqual(pullUp.effectiveLoadKg(entered: 10, bodyWeightKg: 80), 86, accuracy: 0.001)
        let workout = log(pullUp, daysAgo: 1, sets: [(10, 6, 1)])
        XCTAssertEqual(workout.volumeKg, 86 * 6, accuracy: 0.001)
        XCTAssertEqual(workout.completedWorkingSets[0].estimatedOneRepMax, 86 * 1.2, accuracy: 0.001)
    }

    func testBodyweightWithoutBodyWeightCountsAddedOnly() {
        let pullUp = exercise("Pull-Up", equipment: .bodyweight, load: .bodyweight, share: 0.95)
        XCTAssertEqual(pullUp.effectiveLoadKg(entered: 10, bodyWeightKg: nil), 10)
    }

    func testUnloadedBodyweightAddsRepsThenLoad() {
        let pullUp = exercise("Pull-Up", equipment: .bodyweight, load: .bodyweight, share: 0.95, range: 8...15)
        log(pullUp, daysAgo: 4, sets: [(0, 10, 1), (0, 9, 1)])
        XCTAssertEqual(recommend(pullUp).kind, .addReps)
        log(pullUp, daysAgo: 2, sets: [(0, 15, 1), (0, 15, 1)])
        let rec = recommend(pullUp)
        XCTAssertEqual(rec.kind, .addLoadBodyweight)
        XCTAssertEqual(rec.targetWeightKg ?? 0, 2.5, accuracy: 0.001)
    }

    func testAssistedProgressionReducesAssistance() {
        let assisted = exercise("Assisted Pull-Up", equipment: .machine, load: .assisted, share: 0.95, range: 6...12)
        XCTAssertEqual(assisted.effectiveLoadKg(entered: 20, bodyWeightKg: 80), 56, accuracy: 0.001)
        log(assisted, daysAgo: 2, sets: [(20, 12, 2), (20, 12, 2)])
        let rec = recommend(assisted)
        XCTAssertEqual(rec.kind, .increaseLoad)
        XCTAssertEqual(rec.targetWeightKg ?? 0, 15, accuracy: 0.001)
        XCTAssertEqual(rec.headline, String(localized: "Reduce assistance"))
    }

    func testAssistedTopSetIsLeastAssistance() {
        let assisted = exercise("Assisted Dip", equipment: .machine, load: .assisted, share: 0.95)
        log(assisted, daysAgo: 2, sets: [(25, 8, 2), (20, 6, 1)])
        let session = ProgressionEngine.sessions(for: assisted).last!
        XCTAssertEqual(session.topWeightKg, 20)
    }

    func testAssistedDeloadAddsAssistance() {
        let assisted = exercise("Assisted Pull-Up", equipment: .machine, load: .assisted, share: 0.95, range: 6...12)
        for day in [6, 4, 2] {
            log(assisted, daysAgo: day, sets: [(20, 8, 1), (20, 7, 1)])
        }
        let rec = recommend(assisted)
        XCTAssertEqual(rec.kind, .deload)
        // 10 % of 56 kg moved ≈ 5.6 kg more assistance, rounded to the 5 kg machine step.
        XCTAssertEqual(rec.targetWeightKg ?? 0, 25, accuracy: 0.001)
    }

    func testAssistedReachesZero() {
        let assisted = exercise("Assisted Pull-Up", equipment: .machine, load: .assisted, share: 0.95, range: 6...12)
        log(assisted, daysAgo: 2, sets: [(5, 12, 2), (5, 12, 2)])
        let rec = recommend(assisted)
        XCTAssertEqual(rec.targetWeightKg ?? -1, 0, accuracy: 0.001)
        XCTAssertEqual(rec.headline, String(localized: "Try it unassisted"))
        log(assisted, daysAgo: 1, sets: [(0, 8, 1)])
        XCTAssertEqual(recommend(assisted).headline, String(localized: "Go unassisted"))
    }

    // MARK: Load model

    func testLoadModelSteps() {
        let weighted = LoadModel(type: .weight, base: nil)
        XCTAssertEqual(weighted.harder(100, fraction: 0.025, step: 2.5, unit: .kg), 102.5, accuracy: 0.001)
        XCTAssertEqual(weighted.easier(80, fraction: 0.10, step: 2.5, unit: .kg), 72.5, accuracy: 0.001)
        let belt = LoadModel(type: .bodyweight, base: 76)
        XCTAssertEqual(belt.harder(10, fraction: 0.025, step: 2.5, unit: .kg), 12.5, accuracy: 0.001)
        XCTAssertEqual(belt.easier(2.5, fraction: 0.10, step: 2.5, unit: .kg), 0, accuracy: 0.001)
        // Pounds: 225 lb + 2.5 % ≈ 230.6 → rounded to the 5 lb step.
        let pounds = weighted.harder(WeightUnit.lb.toKg(225), fraction: 0.025, step: 5, unit: .lb)
        XCTAssertEqual(WeightUnit.lb.fromKg(pounds), 230, accuracy: 0.001)
    }

    // MARK: Plates and warm-ups

    func testPlateCalculator() {
        let plates = PlateSettings.defaultEnabled(.kg)
        XCTAssertEqual(PlateCalculator.solve(target: 100, bar: 20, plates: plates).perSide, [25, 15])
        XCTAssertEqual(PlateCalculator.solve(target: 102.5, bar: 20, plates: plates).perSide, [25, 15, 1.25])
        let short = PlateCalculator.solve(target: 101, bar: 20, plates: plates)
        XCTAssertEqual(short.total, 100)
        XCTAssertEqual(short.remainder, 1, accuracy: 0.001)
        XCTAssertFalse(short.isExact)
        XCTAssertEqual(PlateCalculator.solve(target: 225, bar: 45, plates: PlateSettings.defaultEnabled(.lb)).perSide, [45, 45])
        XCTAssertEqual(PlateCalculator.solve(target: 20, bar: 20, plates: plates).perSide, [])
    }

    func testWarmupPlan() {
        XCTAssertEqual(WarmupPlanner.plan(working: 100, step: 2.5, bar: 20, isCompound: true), [
            .init(weight: 20, reps: 10), .init(weight: 40, reps: 8), .init(weight: 60, reps: 5), .init(weight: 80, reps: 3),
        ])
        XCTAssertEqual(WarmupPlanner.plan(working: 30, step: 2.5, bar: 20, isCompound: true), [
            .init(weight: 20, reps: 10), .init(weight: 22.5, reps: 3),
        ])
        XCTAssertEqual(WarmupPlanner.plan(working: 20, step: 2, bar: nil, isCompound: false), [
            .init(weight: 10, reps: 10), .init(weight: 14, reps: 5),
        ])
        XCTAssertEqual(WarmupPlanner.plan(working: 0, step: 2.5, bar: 20, isCompound: true), [])
    }

    func testAddWarmupsPutsThemFirst() {
        let bench = exercise()
        let workout = Workout(name: "Now")
        context.insert(workout)
        let entry = WorkoutBuilder.addExercise(bench, to: workout, setCount: 3, context: context)
        let added = WorkoutBuilder.addWarmups(to: entry, workingKg: 100, settings: settings(), context: context)
        XCTAssertGreaterThan(added, 0)
        let sets = entry.orderedSets
        XCTAssertEqual(sets.count, 3 + added)
        XCTAssertTrue(sets.prefix(added).allSatisfy(\.isWarmup))
        XCTAssertTrue(sets.suffix(3).allSatisfy { !$0.isWarmup })
        XCTAssertEqual(sets.map(\.order), Array(0..<sets.count))
        // Running it again replaces, not duplicates.
        let again = WorkoutBuilder.addWarmups(to: entry, workingKg: 100, settings: settings(), context: context)
        XCTAssertEqual(entry.allSets.count, 3 + again)
    }

    // MARK: Routines and supersets

    func testRoutineRotation() {
        let bench = exercise()
        let a = Routine(name: "A", order: 0), b = Routine(name: "B", order: 1), c = Routine(name: "C", order: 2)
        [a, b, c].forEach(context.insert)
        let routines = [a, b, c]
        XCTAssertEqual(RoutineRotation.next(routines: routines, workouts: [])?.name, "A")
        let w1 = log(bench, daysAgo: 3, sets: [(60, 8, 1)], routine: a)
        let w2 = log(bench, daysAgo: 2, sets: [(60, 8, 1)], routine: b)
        XCTAssertEqual(RoutineRotation.next(routines: routines, workouts: [w1, w2])?.name, "C")
        let w3 = log(bench, daysAgo: 1, sets: [(60, 8, 1)], routine: c)
        XCTAssertEqual(RoutineRotation.next(routines: routines, workouts: [w3, w1, w2])?.name, "A")
    }

    func testStartFromRoutineCopiesPlan() {
        let bench = exercise(), row = exercise("Row")
        let routine = Routine(name: "Upper", order: 0)
        context.insert(routine)
        let first = RoutineItem(order: 0, targetSets: 4), second = RoutineItem(order: 1, targetSets: 2)
        [first, second].forEach(context.insert)
        first.exercise = bench
        second.exercise = row
        first.supersetGroup = 1
        second.supersetGroup = 1
        routine.items = [first, second]
        let workout = WorkoutBuilder.newWorkout(from: routine, context: context)
        XCTAssertEqual(workout.name, "Upper")
        XCTAssertEqual(workout.routine?.persistentModelID, routine.persistentModelID)
        XCTAssertEqual(workout.orderedExercises.map { $0.allSets.count }, [4, 2])
        XCTAssertEqual(workout.orderedExercises.map(\.supersetGroup), [1, 1])
    }

    func testSupersetRestRules() {
        let workout = Workout(name: "Now")
        context.insert(workout)
        let a = WorkoutBuilder.addExercise(exercise("A"), to: workout, setCount: 1, context: context)
        let b = WorkoutBuilder.addExercise(exercise("B"), to: workout, setCount: 1, context: context)
        let c = WorkoutBuilder.addExercise(exercise("C"), to: workout, setCount: 1, context: context)
        XCTAssertTrue(WorkoutBuilder.shouldRest(after: a))
        WorkoutBuilder.supersetWithNext(a, in: workout)
        XCTAssertFalse(WorkoutBuilder.shouldRest(after: a))
        XCTAssertTrue(WorkoutBuilder.shouldRest(after: b))
        WorkoutBuilder.supersetWithNext(b, in: workout)
        XCTAssertFalse(WorkoutBuilder.shouldRest(after: b))
        XCTAssertTrue(WorkoutBuilder.shouldRest(after: c))
        WorkoutBuilder.removeFromSuperset(c, in: workout)
        WorkoutBuilder.removeFromSuperset(b, in: workout)
        // Only one member left: the superset dissolves.
        XCTAssertNil(a.supersetGroup)
        XCTAssertTrue(WorkoutBuilder.shouldRest(after: a))
    }

    func testMakeRoutineFromWorkout() {
        let bench = exercise()
        let workout = log(bench, daysAgo: 1, sets: [(60, 8, 1), (60, 8, 1), (60, 7, 1)])
        let routine = WorkoutBuilder.makeRoutine(from: workout, name: "Push", context: context)
        XCTAssertEqual(routine.orderedItems.count, 1)
        XCTAssertEqual(routine.orderedItems.first?.targetSets, 3)
    }

    // MARK: Backup

    func testBackupRoundTrip() throws {
        let pullUp = exercise("Pull-Up", equipment: .bodyweight, load: .bodyweight, share: 0.95)
        pullUp.notes = "Shoulder-width grip"
        pullUp.restOverride = 165
        let routine = WorkoutBuilder.makeRoutine(from: log(pullUp, daysAgo: 3, sets: [(5, 8, 2)]), name: "Pull", context: context)
        log(pullUp, daysAgo: 1, sets: [(7.5, 6, 1), (7.5, 6, 0)], routine: routine)
        context.insert(BodyWeightEntry(date: .now, weightKg: 81.5))
        try context.save()

        let data = try BackupService.encode(BackupService.makeBackup(context: context))
        let decoded = try BackupService.decode(data)

        let other = try ModelContainer(for: Schema(FrivikLiftSchema.models), configurations: [ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)])
        let summary = try BackupService.restore(decoded, context: other.mainContext)
        XCTAssertEqual(summary.workouts, 2)
        XCTAssertEqual(summary.routines, 1)
        XCTAssertEqual(summary.bodyWeights, 1)

        let restored = try other.mainContext.fetch(FetchDescriptor<Exercise>()).first { $0.key == pullUp.key }
        XCTAssertEqual(restored?.notes, "Shoulder-width grip")
        XCTAssertEqual(restored?.restOverride, 165)
        XCTAssertEqual(restored?.loadType, .bodyweight)
        let sessions = ProgressionEngine.sessions(for: try XCTUnwrap(restored))
        XCTAssertEqual(sessions.count, 2)
        XCTAssertEqual(sessions.last?.sets.map(\.weightKg), [7.5, 7.5])
        XCTAssertEqual(sessions.last?.sets.map(\.rir), [1, 0])
        let workouts = try other.mainContext.fetch(FetchDescriptor<Workout>())
        XCTAssertEqual(workouts.filter { $0.routine?.name == "Pull" }.count, 1)
    }

    func testRejectsOtherFiles() {
        XCTAssertThrowsError(try BackupService.decode(Data("{\"hello\": 1}".utf8)))
    }

    // MARK: Catalog

    func testCatalogKeysAreUnique() {
        let keys = ExerciseCatalog.all.map(\.key)
        XCTAssertEqual(Set(keys).count, keys.count)
        XCTAssertGreaterThanOrEqual(keys.count, 195)
    }

    func testCatalogBodyweightShares() {
        let pushUp = ExerciseCatalog.all.first { $0.name == "Push-Up" }
        XCTAssertEqual(pushUp?.resolvedLoadType, .bodyweight)
        XCTAssertEqual(pushUp?.bodyweightFactor, 0.64)
        let assisted = ExerciseCatalog.all.first { $0.name == "Assisted Pull-Up" }
        XCTAssertEqual(assisted?.resolvedLoadType, .assisted)
        XCTAssertNil(ExerciseCatalog.all.first { $0.name == "Back Squat" }?.bodyweightFactor)
        // Every name in the share table exists in the catalog.
        let names = Set(ExerciseCatalog.all.map(\.name))
        for name in ExerciseCatalog.bodyweightShares.keys {
            XCTAssertTrue(names.contains(name), "\(name) is not in the catalog")
        }
    }

    func testMovementPatterns() {
        XCTAssertEqual(MovementPattern.classify(name: "Pull-Up", muscle: .lats), .verticalPull)
        XCTAssertEqual(MovementPattern.classify(name: "Barbell Row", muscle: .upperBack), .horizontalPull)
        XCTAssertEqual(MovementPattern.classify(name: "Back Squat", muscle: .quads), .squat)
        XCTAssertEqual(MovementPattern.classify(name: "Romanian Deadlift", muscle: .hamstrings), .hinge)
        XCTAssertEqual(MovementPattern.classify(name: "Overhead Press", muscle: .frontDelts), .verticalPush)
        XCTAssertEqual(MovementPattern.classify(name: "Barbell Bench Press", muscle: .chest), .horizontalPush)
        XCTAssertEqual(MovementPattern.classify(name: "Close-Grip Bench Press", muscle: .triceps), .horizontalPush)
        XCTAssertEqual(MovementPattern.classify(name: "Triceps Pushdown", muscle: .triceps), .armIsolation)
        XCTAssertEqual(MovementPattern.classify(name: "Dumbbell Lateral Raise", muscle: .sideDelts), .raise)
        XCTAssertEqual(MovementPattern.classify(name: "Standing Calf Raise", muscle: .calves), .calf)
        XCTAssertEqual(MovementPattern.classify(name: "Hanging Leg Raise", muscle: .abs), .core)
        XCTAssertEqual(MovementPattern.classify(name: "Leg Extension", muscle: .quads), .legIsolation)
        XCTAssertEqual(MovementPattern.classify(name: "Walking Lunge", muscle: .quads), .squat)
        XCTAssertEqual(MovementPattern.classify(name: "Farmer's Carry", muscle: .forearms), .carry)
    }

    // MARK: Apple Watch

    private func watchSet(_ id: String, warmup: Bool = false, done: Bool = false) -> WatchSet {
        WatchSet(id: id, label: warmup ? "W" : id, isWarmup: warmup, isCompleted: done, weightKg: 60, reps: 8, rir: nil, previous: nil)
    }

    private func watchExercise(_ id: String, sets: [WatchSet], letter: String? = nil, restsAfter: Bool = true) -> WatchExercise {
        WatchExercise(id: id, name: id, loadLabel: "kg", allowsZeroWeight: false, advice: nil, adviceDetail: nil,
                      stepKg: 2.5, supersetLetter: letter, restSeconds: 150, restsAfter: restsAfter, sets: sets)
    }

    private func watchWorkout(_ exercises: [WatchExercise]) -> WatchWorkout {
        WatchWorkout(id: "w", name: "Push", startedAt: .now, exercises: exercises, restStartedAt: nil, restEndsAt: nil)
    }

    func testWatchNextSetAlternatesInSupersets() {
        let workout = watchWorkout([
            watchExercise("bench", sets: [watchSet("b1", done: true), watchSet("b2")]),
            watchExercise("curl", sets: [watchSet("c1"), watchSet("c2")], letter: "A", restsAfter: false),
            watchExercise("dip", sets: [watchSet("d1"), watchSet("d2")], letter: "A"),
        ])
        // Bench first, then the superset alternates: curl 1, dip 1, curl 2, dip 2.
        XCTAssertEqual(workout.nextPosition(), WatchPosition(exerciseIndex: 0, setIndex: 1))
        var current = workout
        var order: [String] = []
        while let position = current.nextPosition() {
            let set = current.exercises[position.exerciseIndex].sets[position.setIndex]
            order.append(set.id)
            current = current.applying(.completeSet(setID: set.id, weightKg: 60, reps: 8), autoRest: true)
        }
        XCTAssertEqual(order, ["b2", "c1", "d1", "c2", "d2"])
    }

    func testWatchCompletingSetStartsRestLikeThePhone() {
        let now = Date(timeIntervalSince1970: 1_000)
        let workout = watchWorkout([
            watchExercise("bench", sets: [watchSet("w1", warmup: true), watchSet("b1")]),
            watchExercise("curl", sets: [watchSet("c1")], letter: "A", restsAfter: false),
            watchExercise("dip", sets: [watchSet("d1")], letter: "A"),
        ])
        // Warm-up: 60 s. Working set: the exercise's rest.
        let afterWarmup = workout.applying(.completeSet(setID: "w1", weightKg: 20, reps: 10), autoRest: true, now: now)
        XCTAssertEqual(afterWarmup.restEndsAt, now.addingTimeInterval(60))
        let afterBench = afterWarmup.applying(.completeSet(setID: "b1", weightKg: 62.5, reps: 7), autoRest: true, now: now)
        XCTAssertEqual(afterBench.restEndsAt, now.addingTimeInterval(150))
        XCTAssertEqual(afterBench.exercises[0].sets[1].weightKg, 62.5)
        XCTAssertEqual(afterBench.exercises[0].sets[1].reps, 7)
        // Middle of a superset: no rest; after the last exercise of the round: rest.
        let afterCurl = afterBench.applying(.completeSet(setID: "c1", weightKg: 20, reps: 12), autoRest: true, now: now)
        XCTAssertNil(afterCurl.restEndsAt)
        let afterDip = afterCurl.applying(.completeSet(setID: "d1", weightKg: 0, reps: 10), autoRest: true, now: now)
        XCTAssertNotNil(afterDip.restEndsAt)
        XCTAssertNil(afterDip.applying(.skipRest, autoRest: true, now: now).restEndsAt)
        // Without automatic rest nothing starts.
        XCTAssertNil(workout.applying(.completeSet(setID: "b1", weightKg: 60, reps: 8), autoRest: false, now: now).restEndsAt)
        // Adding a set copies the last working set.
        let added = workout.applying(.addSet(exerciseID: "bench"), autoRest: true)
        XCTAssertEqual(added.exercises[0].sets.count, 3)
        XCTAssertEqual(added.exercises[0].sets[2].label, "2")
    }

    func testSetOrderAlternatesSupersetsAndSkipsDoneSets() {
        // Bench (done 1 of 2), then curl + dip as a superset.
        let groups: [Int?] = [nil, 7, 7]
        var done = [[true, false], [false, false], [false, false]]
        XCTAssertTrue(SetOrder.next(groups: groups, completed: done)! == (0, 1))
        done[0][1] = true
        XCTAssertTrue(SetOrder.next(groups: groups, completed: done)! == (1, 0))
        done[1][0] = true
        XCTAssertTrue(SetOrder.next(groups: groups, completed: done)! == (2, 0))
        done[2][0] = true
        XCTAssertTrue(SetOrder.next(groups: groups, completed: done)! == (1, 1))
        done[1][1] = true
        done[2][1] = true
        XCTAssertNil(SetOrder.next(groups: groups, completed: done))
    }

    func testWatchIDsAreStable() throws {
        let workout = Workout(name: "Now")
        context.insert(workout)
        try context.save()
        let first = WatchBridge.id(of: workout)
        XCTAssertFalse(first.isEmpty)
        for _ in 0..<50 { XCTAssertEqual(WatchBridge.id(of: workout), first) }
    }

    func testWatchStateRoundTrip() throws {
        let state = WatchState(sentAt: Date(timeIntervalSince1970: 100), ackSeq: 4, unit: "kg", autoRest: true,
                               workout: watchWorkout([watchExercise("bench", sets: [watchSet("b1")])]),
                               routines: [WatchRoutine(id: "r", name: "Push", isNext: true, exerciseCount: 4)], ended: nil)
        let data = try WatchLink.encoder.encode(state)
        let decoded = try WatchLink.decoder.decode(WatchState.self, from: data)
        XCTAssertEqual(decoded.ackSeq, 4)
        XCTAssertEqual(decoded.workout?.exercises.first?.sets.first?.id, "b1")
        var later = decoded
        later.sentAt = .now
        XCTAssertTrue(later.sameContent(as: decoded))
        later.ackSeq = 5
        XCTAssertFalse(later.sameContent(as: decoded))
        let command = WatchCommand(seq: 7, kind: .completeSet(setID: "b1", weightKg: 60, reps: 8))
        XCTAssertEqual(try WatchLink.decoder.decode(WatchCommand.self, from: WatchLink.encoder.encode(command)), command)
    }

    func testFinishRemovesUncheckedSetsAndEndsWorkout() {
        let appState = AppState()
        let workout = WorkoutBuilder.newWorkout(from: nil as Workout?, context: context)
        let entry = WorkoutBuilder.addExercise(exercise(), to: workout, setCount: 3, context: context)
        let first = entry.orderedSets[0]
        first.weightKg = 60
        first.reps = 8
        WorkoutBuilder.markCompleted(first)
        XCTAssertTrue(appState.finish(workout, context: context))
        XCTAssertNotNil(workout.endedAt)
        XCTAssertEqual(appState.summary, workout)
        XCTAssertEqual(entry.allSets.count, 1)
        XCTAssertNil(WorkoutBuilder.activeWorkout(in: context))
    }

    func testFinishWithNothingCheckedDiscards() async throws {
        let appState = AppState()
        let workout = WorkoutBuilder.newWorkout(from: nil as Workout?, context: context)
        WorkoutBuilder.addExercise(exercise(), to: workout, setCount: 2, context: context)
        XCTAssertFalse(appState.finish(workout, context: context))
        try await Task.sleep(for: .milliseconds(650))
        XCTAssertNil(WorkoutBuilder.activeWorkout(in: context))
        XCTAssertNil(appState.summary)
    }

    func testSuggestionUsesWeightFromEarlierSet() {
        let workout = WorkoutBuilder.newWorkout(from: nil as Workout?, context: context)
        let entry = WorkoutBuilder.addExercise(exercise(), to: workout, setCount: 2, context: context)
        let sets = entry.orderedSets
        sets[0].weightKg = 70
        sets[0].reps = 6
        WorkoutBuilder.markCompleted(sets[0])
        let suggestion = SetSuggestions.suggestion(for: 1, in: entry.orderedSets, history: nil, loadType: .weight)
        XCTAssertEqual(suggestion.weightKg, 70)
        XCTAssertEqual(SetSuggestions.label(for: 1, in: entry.orderedSets), "2")
        // No recommendation: repeat the reps of the set just done.
        XCTAssertEqual(suggestion.reps, 6)
    }

    func testShortSetLowersTheNextSuggestion() throws {
        let bench = exercise(range: 6...10)
        log(bench, daysAgo: 3, sets: [(60, 8, 2), (60, 8, 2), (60, 8, 2)])
        try context.save()
        let history = ExerciseHistoryContext.build(for: bench, before: nil, settings: settings())
        let workout = WorkoutBuilder.newWorkout(from: nil as Workout?, context: context)
        let entry = WorkoutBuilder.addExercise(bench, to: workout, setCount: 3, context: context)
        let sets = entry.orderedSets
        let target = try XCTUnwrap(SetSuggestions.suggestion(for: 0, in: sets, history: history, loadType: .weight).reps)

        // Hitting the target keeps it for the next set.
        sets[0].weightKg = 60
        sets[0].reps = target
        WorkoutBuilder.markCompleted(sets[0])
        XCTAssertEqual(SetSuggestions.suggestion(for: 1, in: entry.orderedSets, history: history, loadType: .weight).reps, target)

        // Falling short: the next set suggests what was managed.
        sets[1].weightKg = 60
        sets[1].reps = target - 2
        WorkoutBuilder.markCompleted(sets[1])
        XCTAssertEqual(SetSuggestions.suggestion(for: 2, in: entry.orderedSets, history: history, loadType: .weight).reps, target - 2)
    }
}
