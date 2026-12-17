import SwiftUI
import SwiftData

struct TrainView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var context
    @AppStorage(SettingsKey.unit) private var unit: WeightUnit = .localeDefault

    @Query(filter: #Predicate<Workout> { $0.endedAt == nil }, sort: \Workout.startedAt, order: .reverse)
    private var activeWorkouts: [Workout]

    @Query(filter: #Predicate<Workout> { $0.endedAt != nil }, sort: \Workout.startedAt, order: .reverse)
    private var finished: [Workout]

    @Query(sort: \Routine.order) private var routines: [Routine]

    @AppStorage("introComplete") private var introComplete = false
    @State private var plans = false
    @State private var editingRoutine: Routine?
    @AppStorage("showRecovery") private var showRecovery = false
    @AppStorage("weeklyTarget") private var weeklyTarget = 3
    @State private var creatingRoutine = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HStack {
                        Text(Date.now, format: .dateTime.weekday(.wide).day().month(.wide))
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.secondary)
                        Spacer()
                        FrivikLiftMascot(weeklyGoalReached ? .medal : .curl, size: 60)
                    }

                    if let active = activeWorkouts.first {
                        resumeCard(active)
                    } else if let next = nextRoutine {
                        routineHero(next)
                        emptyWorkoutButton
                    } else {
                        startCard
                    }

                    weekSummary
                    if showRecovery { RecoveryCard() }

                    routinesSection

                    if routines.isEmpty && templates.isEmpty {
                        welcomeCard
                    } else if !templates.isEmpty {
                        templatesSection
                    }
                }
                .padding()
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Train")
            .onAppear {
                if !introComplete && routines.isEmpty && finished.isEmpty && activeWorkouts.isEmpty {
                    plans = true
                }
            }
            .sheet(isPresented: $plans, onDismiss: { introComplete = true }) { StarterPlans() }
            .sheet(item: $editingRoutine) { routine in
                RoutineEditorView(routine: routine)
            }
            .sheet(isPresented: $creatingRoutine) {
                RoutineEditorView(routine: nil)
            }
        }
    }

    private var weeklyGoalReached: Bool {
        let start = TrainingAnalytics.weekStart(for: .now)
        return finished.prefix(weeklyTarget).filter { $0.startedAt >= start }.count >= weeklyTarget
    }

    private var nextRoutine: Routine? {
        RoutineRotation.next(routines: routines, workouts: Array(finished.prefix(50)))
    }

    // MARK: Routines

    private func routineHero(_ routine: Routine) -> some View {
        let names = routine.orderedItems.compactMap { $0.exercise?.displayName }
        let durations = finished.filter { $0.routine == routine }.prefix(5).map(\.duration)
        let estimate = durations.isEmpty ? "" : " · ≈ " + Fmt.duration(durations.reduce(0, +) / Double(durations.count))
        return Button {
            appState.startWorkout(routine: routine, context: context)
        } label: {
            heroLabel(
                symbol: "play.fill",
                title: Text("Start \(routine.name)"),
                subtitle: Text("Up next · \(Fmt.exercises(names.count))") + Text(estimate)
            )
        }
        .buttonStyle(.plain)
        .accessibilityHint(names.joined(separator: ", "))
    }

    private var emptyWorkoutButton: some View {
        Button {
            appState.startWorkout(context: context)
        } label: {
            Label("Start an empty workout", systemImage: "plus")
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.accent)
    }

    private var routinesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Routines")
                    .font(.title3.weight(.bold))
                Spacer()
                if !routines.isEmpty {
                    NavigationLink("Manage") { RoutinesView() }
                        .font(.subheadline.weight(.semibold))
                }
                Button {
                    creatingRoutine = true
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.title3)
                }
                .accessibilityLabel("New routine")
            }
            Button { plans = true } label: {
                Label("Training plans", systemImage: "list.bullet.clipboard")
            }
            if routines.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Save the workouts you repeat (Push, Pull, Legs, Upper A…) and start them with one tap. Frivik Lift rotates through them in order and fills in your targets.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Button {
                        creatingRoutine = true
                    } label: {
                        Label("Create a routine", systemImage: "list.bullet.rectangle")
                            .font(.subheadline.weight(.semibold))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()
            } else {
                ForEach(routines) { routine in
                    routineCard(routine)
                }
            }
        }
    }

    private func routineCard(_ routine: Routine) -> some View {
        HStack(spacing: 12) {
            Button {
                editingRoutine = routine
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(routine.name)
                            .font(.headline)
                            .foregroundStyle(Color.primary)
                        if routine.persistentModelID == nextRoutine?.persistentModelID {
                            Text("Up next")
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Theme.accent.opacity(0.15), in: Capsule())
                                .foregroundStyle(Theme.accent)
                        }
                    }
                    Text(routine.orderedItems.compactMap { $0.exercise?.displayName }.joined(separator: " · "))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    if let last = routine.lastPerformed {
                        Text("Last done \(Text(last, format: .relative(presentation: .named)))")
                    } else {
                        Text("Not done yet")
                    }
                }
                .font(.caption)
                .foregroundStyle(.tertiary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Edit routine")

            Button {
                appState.startWorkout(routine: routine, context: context)
            } label: {
                Image(systemName: "play.circle.fill")
                    .font(.largeTitle)
                    .foregroundStyle(Theme.accent)
            }
            .buttonStyle(.plain)
            .disabled(!activeWorkouts.isEmpty)
            .opacity(activeWorkouts.isEmpty ? 1 : 0.4)
            .accessibilityLabel("Start \(routine.name)")
        }
        .card()
    }

    // MARK: Cards

    private var startCard: some View {
        Button {
            appState.startWorkout(context: context)
        } label: {
            heroLabel(
                symbol: "play.fill",
                title: Text("Start Workout"),
                subtitle: Text("Log as you go and add exercises on the fly")
            )
        }
        .buttonStyle(.plain)
    }

    private func resumeCard(_ workout: Workout) -> some View {
        Button {
            appState.presentedWorkout = workout
        } label: {
            heroLabel(
                symbol: "figure.strengthtraining.traditional",
                title: Text("Resume \(workout.name)"),
                subtitle: Text("In progress · \(Text(workout.startedAt, style: .timer)) · \(Fmt.sets(workout.completedWorkingSets.count))")
            )
        }
        .buttonStyle(.plain)
    }

    private func heroLabel(symbol: String, title: Text, subtitle: Text) -> some View {
        HStack(spacing: 16) {
            Image(systemName: symbol)
                .font(.title2.weight(.semibold))
                .frame(width: 54, height: 54)
                .background(.white.opacity(0.22), in: Circle())
            VStack(alignment: .leading, spacing: 4) {
                title
                    .font(.title3.weight(.bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                subtitle
                    .font(.subheadline)
                    .opacity(0.9)
                    .monospacedDigit()
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.headline)
        }
        .foregroundStyle(.white)
        .padding(20)
        .background(Theme.gradient, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: Theme.accent.opacity(0.35), radius: 16, y: 8)
    }

    private var weekSummary: some View {
        let thisWeek = TrainingAnalytics.weekStart(for: .now)
        let weekWorkouts = finished.filter { $0.startedAt >= thisWeek }
        return VStack(spacing: 12) {
            VStack(spacing: 12) {
                HStack {
                    ZStack {
                        Circle().stroke(.secondary.opacity(0.15), lineWidth: 6)
                        Circle().trim(from: 0, to: min(1, CGFloat(weekWorkouts.count) / CGFloat(max(1, weeklyTarget))))
                            .stroke(Theme.accent, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        Text("\(weekWorkouts.count)/\(weeklyTarget)").font(.caption.bold())
                    }.frame(width: 50, height: 50)
                    Stepper("Weekly goal", value: $weeklyTarget, in: 1...14).font(.headline)
                }
                HStack {
                    ForEach(0..<7, id: \.self) { offset in
                        let day = Calendar.current.date(byAdding: .day, value: offset, to: thisWeek) ?? thisWeek
                        let trained = weekWorkouts.contains { Calendar.current.isDate($0.startedAt, inSameDayAs: day) }
                        VStack {
                            Text(day, format: .dateTime.weekday(.abbreviated)).font(.caption)
                            Image(systemName: trained ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(trained ? Theme.accent : Color.secondary)
                        }.frame(maxWidth: .infinity)
                    }
                }
            }.card()
            HStack(spacing: 12) {
                StatTile(title: "Sets this week", value: "\(weekWorkouts.reduce(0) { $0 + $1.completedWorkingSets.count })", symbol: "checkmark.circle.fill", tint: .green)
                StatTile(title: "Week streak", value: "\(TrainingAnalytics.weekStreak(finished))", symbol: "flame.fill", tint: .orange)
            }
        }
    }

    private var welcomeCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("How Frivik Lift works", systemImage: "sparkles")
                .font(.headline)
            Text("Start a workout, add exercises and check off each set. After every session Frivik Lift suggests your next weight and reps using double progression, and tracks your weekly volume per muscle.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    // MARK: Templates

    /// Recent workouts with distinct exercise lists, to repeat with one tap.
    private var templates: [Workout] {
        var seen = Set<String>()
        var result: [Workout] = []
        for workout in finished {
            let signature = workout.orderedExercises.compactMap { $0.exercise?.key }.joined(separator: ",")
            guard !signature.isEmpty, !seen.contains(signature) else { continue }
            seen.insert(signature)
            result.append(workout)
            if result.count == 3 { break }
        }
        return result
    }

    private var templatesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Repeat a recent workout")
                .font(.title3.weight(.bold))
            ForEach(templates) { workout in
                Button {
                    appState.startWorkout(from: workout, context: context)
                } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(workout.name)
                                .font(.headline)
                            Text(workout.orderedExercises.compactMap { $0.exercise?.displayName }.joined(separator: " · "))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                            Text(workout.startedAt, format: .relative(presentation: .named))
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "play.circle.fill")
                            .font(.title)
                            .foregroundStyle(Theme.accent)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card()
                }
                .buttonStyle(.plain)
                .disabled(!activeWorkouts.isEmpty)
                .opacity(activeWorkouts.isEmpty ? 1 : 0.5)
            }
            if !activeWorkouts.isEmpty {
                Text("Finish your current workout to start another.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
