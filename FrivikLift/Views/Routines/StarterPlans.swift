import SwiftUI
import SwiftData

struct StarterPlan: Identifiable {
    let title: String
    let days: [(String, [String])]
    var id: String { title }

    static let plans = [
        StarterPlan(title: String(localized: "Full body"), days: [
            (String(localized: "Full body") + " A", ["Leg Press", "Machine Chest Press", "Seated Cable Row", "Seated Leg Curl"]),
            (String(localized: "Full body") + " B", ["Goblet Squat", "Dumbbell Bench Press", "Lat Pulldown", "Dumbbell Romanian Deadlift"])
        ]),
        StarterPlan(title: String(localized: "Upper / lower"), days: [
            (String(localized: "Upper body"), ["Barbell Bench Press", "Seated Cable Row", "Overhead Press", "Lat Pulldown"]),
            (String(localized: "Lower body"), ["Back Squat", "Romanian Deadlift", "Leg Extension", "Standing Calf Raise"])
        ]),
        StarterPlan(title: "Push / Pull / Legs", days: [
            (BodyRegion.push.name, ["Barbell Bench Press", "Overhead Press", "Dumbbell Lateral Raise", "Triceps Pushdown"]),
            (BodyRegion.pull.name, ["Lat Pulldown", "Seated Cable Row", "Dumbbell Curl"]),
            (BodyRegion.legs.name, ["Back Squat", "Leg Press", "Seated Leg Curl", "Standing Calf Raise"])
        ])
    ]

    @MainActor
    func install(in context: ModelContext) throws {
        let catalog = try context.fetch(FetchDescriptor<Exercise>())
        let routines = try context.fetch(FetchDescriptor<Routine>())
        var order = (routines.map(\.order).max() ?? -1) + 1
        try context.save()
        do {
            for (name, names) in days {
                let exercises = names.compactMap { title in catalog.first { $0.key == ExerciseCatalog.slug(title) } }
                guard exercises.count == names.count else { throw CocoaError(.fileReadNoSuchFile) }
                if routines.contains(where: {
                    $0.orderedItems.compactMap { $0.exercise?.key } == exercises.map(\.key)
                }) { continue }
                let routine = Routine(name: name, order: order)
                order += 1
                context.insert(routine)
                routine.items = exercises.enumerated().map { index, exercise in
                    let item = RoutineItem(order: index, targetSets: 3)
                    context.insert(item)
                    item.exercise = exercise
                    return item
                }
            }
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }
}

struct StarterPlans: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @AppStorage("weeklyTarget") private var weeklyTarget = 3
    @AppStorage("introComplete") private var introComplete = false
    @State private var failure: String?
    @State private var selected = 0

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Choose a routine, log your sets and get a target for next time. You can edit every routine later.")
                    Stepper(value: $weeklyTarget, in: 1...14) {
                        LabeledContent("Weekly goal", value: "\(weeklyTarget)")
                    }
                }
                Section("Training plans") {
                    Picker("Plan", selection: $selected) {
                        ForEach(StarterPlan.plans.indices, id: \.self) { i in
                            Text(StarterPlan.plans[i].title).tag(i)
                        }
                    }
                    ForEach(StarterPlan.plans[selected].days, id: \.0) { day in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(day.0).bold()
                            ForEach(day.1, id: \.self) { name in
                                Text("3 × " + ExerciseNames.localized(name)).font(.subheadline)
                            }
                        }
                    }
                }
                Section {
                    Button("Add routines") {
                        do {
                            try StarterPlan.plans[selected].install(in: context)
                            introComplete = true
                            dismiss()
                        } catch { failure = error.localizedDescription }
                    }.buttonStyle(.borderedProminent)
                    if let failure { Text(failure).foregroundStyle(.red) }
                } footer: {
                    Text("Existing routines stay in place. Matching routines are skipped.")
                }
            }
            .navigationTitle("Training plans")
            .toolbar { Button("Close") { introComplete = true; dismiss() } }
        }
    }
}
