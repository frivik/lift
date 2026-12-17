import SwiftUI
import SwiftData

/// Creates a custom exercise (`exercise == nil`) or edits an existing custom one.
struct ExerciseEditorView: View {
    let exercise: Exercise?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @State private var name = ""
    @State private var muscle: Muscle = .chest
    @State private var secondary: Set<Muscle> = []
    @State private var equipment: Equipment = .barbell
    @State private var mechanic: Mechanic = .compound
    @State private var loadType: LoadType = .weight
    @State private var loaded = false

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    TextField("e.g. Incline Hammer Curl", text: $name)
                        .textInputAutocapitalization(.words)
                }
                Section("Details") {
                    Picker("Primary muscle", selection: $muscle) {
                        ForEach(Muscle.allCases) { Text($0.name).tag($0) }
                    }
                    Picker("Equipment", selection: $equipment) {
                        ForEach(Equipment.allCases) { Text($0.name).tag($0) }
                    }
                    Picker("Type", selection: $mechanic) {
                        ForEach(Mechanic.allCases) { Text($0.name).tag($0) }
                    }
                }
                Section {
                    Picker("What you enter", selection: $loadType) {
                        ForEach(LoadType.allCases) { Text($0.name).tag($0) }
                    }
                } footer: {
                    Text(loadType.entryHint)
                }
                Section {
                    ForEach(Muscle.allCases.filter { $0 != muscle }) { item in
                        Button {
                            if secondary.contains(item) {
                                secondary.remove(item)
                            } else {
                                secondary.insert(item)
                            }
                        } label: {
                            HStack {
                                Text(item.name).foregroundStyle(.primary)
                                Spacer()
                                if secondary.contains(item) {
                                    Image(systemName: "checkmark").foregroundStyle(Theme.accent)
                                }
                            }
                        }
                    }
                } header: {
                    Text("Secondary muscles")
                } footer: {
                    Text("Secondary muscles count as half a set in your weekly volume.")
                }
            }
            .navigationTitle(exercise == nil ? Text("New Exercise") : Text("Edit Exercise"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .fontWeight(.semibold)
                        .disabled(trimmedName.isEmpty)
                }
            }
            .onAppear(perform: load)
            .onChange(of: equipment) { _, newValue in
                if newValue == .bodyweight && loadType == .weight { loadType = .bodyweight }
                if newValue != .bodyweight && loadType == .bodyweight && newValue != .other { loadType = .weight }
            }
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard let exercise else { return }
        name = exercise.name
        muscle = exercise.muscle
        secondary = Set(exercise.secondary)
        equipment = exercise.equipment
        mechanic = exercise.mechanic
        loadType = exercise.loadType
    }

    private func save() {
        let secondaryList = Muscle.allCases.filter { secondary.contains($0) && $0 != muscle }
        if let exercise {
            exercise.name = trimmedName
            exercise.muscle = muscle
            exercise.secondary = secondaryList
            exercise.equipment = equipment
            exercise.mechanic = mechanic
            exercise.loadType = loadType
        } else {
            let created = Exercise(
                key: "custom-\(UUID().uuidString.lowercased())",
                name: trimmedName,
                muscle: muscle,
                secondary: secondaryList,
                equipment: equipment,
                mechanic: mechanic,
                isCustom: true
            )
            created.loadType = loadType
            context.insert(created)
        }
        context.saveReportingErrors()
        dismiss()
    }
}
