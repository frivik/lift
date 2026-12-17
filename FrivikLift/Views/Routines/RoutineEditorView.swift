import SwiftUI
import SwiftData

/// Creates a routine (`routine == nil`) or edits one. Changes apply on Save.
struct RoutineEditorView: View {
    let routine: Routine?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    private struct DraftItem: Identifiable {
        let id = UUID()
        var exercise: Exercise
        var sets: Int
        var superset: Int?
    }

    @State private var name = ""
    @State private var notes = ""
    @State private var items: [DraftItem] = []
    @State private var loaded = false
    @State private var showPicker = false
    @State private var confirmDelete = false

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            List {
                Section("Name") {
                    TextField("e.g. Push Day, Upper A", text: $name)
                        .textInputAutocapitalization(.words)
                }

                Section {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        row(item, index: index)
                    }
                    .onMove { items.move(fromOffsets: $0, toOffset: $1) }
                    .onDelete { offsets in
                        items.remove(atOffsets: offsets)
                        cleanSupersets()
                    }
                    Button {
                        showPicker = true
                    } label: {
                        Label("Add Exercises", systemImage: "plus.circle.fill")
                    }
                } header: {
                    Text("Exercises")
                } footer: {
                    Text("Drag to reorder. Tap the link icon to do an exercise as a superset with the next one (no rest in between).")
                }

                Section("Notes") {
                    TextField("Optional", text: $notes, axis: .vertical)
                        .lineLimit(1...4)
                }

                if routine != nil {
                    Section {
                        Button("Delete Routine", role: .destructive) { confirmDelete = true }
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle(routine == nil ? Text("New Routine") : Text("Edit Routine"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .fontWeight(.semibold)
                        .disabled(trimmedName.isEmpty || items.isEmpty)
                }
            }
            .sheet(isPresented: $showPicker) {
                ExercisePickerView { selected in
                    for exercise in selected {
                        items.append(DraftItem(exercise: exercise, sets: 3, superset: nil))
                    }
                }
            }
            .confirmationDialog("Delete this routine?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete Routine", role: .destructive, action: delete)
            } message: {
                Text("Workouts you've already logged with it are kept.")
            }
            .onAppear(perform: load)
        }
    }

    private func row(_ item: DraftItem, index: Int) -> some View {
        HStack(spacing: 12) {
            ExerciseIcon(exercise: item.exercise, size: 34)
            VStack(alignment: .leading, spacing: 4) {
                Text(item.exercise.displayName)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                if let letter = supersetLetter(for: index) {
                    Text("Superset \(letter)")
                        .font(.caption2.weight(.bold))
                        .textCase(.uppercase)
                        .foregroundStyle(Theme.accent)
                }
                Stepper(value: Binding(
                    get: { items[safe: index]?.sets ?? 3 },
                    set: { if items.indices.contains(index) { items[index].sets = $0 } }
                ), in: 1...10) {
                    Text(Fmt.sets(item.sets))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            if index < items.count - 1 {
                Button {
                    toggleSuperset(at: index)
                } label: {
                    Image(systemName: isLinkedWithNext(index) ? "link.circle.fill" : "link.circle")
                        .font(.title2)
                        .foregroundStyle(isLinkedWithNext(index) ? Theme.accent : Color.secondary)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(isLinkedWithNext(index) ? Text("Unlink from next exercise") : Text("Superset with next exercise"))
            }
        }
        .padding(.vertical, 2)
    }

    // MARK: Supersets

    private func isLinkedWithNext(_ index: Int) -> Bool {
        guard let group = items[safe: index]?.superset else { return false }
        return items[safe: index + 1]?.superset == group
    }

    private func toggleSuperset(at index: Int) {
        guard items.indices.contains(index + 1) else { return }
        if isLinkedWithNext(index) {
            // Split the group after this item.
            let group = items[index].superset
            let fresh = (items.compactMap(\.superset).max() ?? 0) + 1
            for later in (index + 1)..<items.count where items[later].superset == group {
                items[later].superset = fresh
            }
        } else {
            let group = items[index].superset ?? items[index + 1].superset ?? ((items.compactMap(\.superset).max() ?? 0) + 1)
            let nextGroup = items[index + 1].superset
            items[index].superset = group
            for later in (index + 1)..<items.count where later == index + 1 || (nextGroup != nil && items[later].superset == nextGroup) {
                items[later].superset = group
            }
        }
        cleanSupersets()
    }

    /// Groups must be consecutive runs of 2+ exercises; anything else is cleared.
    private func cleanSupersets() {
        var index = 0
        while index < items.count {
            guard let group = items[index].superset else { index += 1; continue }
            var end = index
            while end + 1 < items.count && items[end + 1].superset == group { end += 1 }
            if end == index { items[index].superset = nil }
            index = end + 1
        }
    }

    private func supersetLetter(for index: Int) -> String? {
        guard let group = items[safe: index]?.superset else { return nil }
        var seen: [Int] = []
        for item in items {
            if let value = item.superset, !seen.contains(value) { seen.append(value) }
        }
        guard let position = seen.firstIndex(of: group) else { return nil }
        return String(UnicodeScalar(UInt8(65 + position % 26)))
    }

    // MARK: Load / save

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard let routine else { return }
        name = routine.name
        notes = routine.notes
        items = routine.orderedItems.compactMap { item in
            item.exercise.map { DraftItem(exercise: $0, sets: item.targetSets, superset: item.supersetGroup) }
        }
    }

    private func save() {
        cleanSupersets()
        let target: Routine
        if let routine {
            target = routine
            for old in routine.items ?? [] {
                context.delete(old)
            }
            target.items = []
        } else {
            let count = (try? context.fetchCount(FetchDescriptor<Routine>())) ?? 0
            target = Routine(name: trimmedName, order: count)
            context.insert(target)
        }
        target.name = trimmedName
        target.notes = notes
        var created: [RoutineItem] = []
        for (index, draft) in items.enumerated() {
            let item = RoutineItem(order: index, targetSets: draft.sets)
            context.insert(item)
            item.exercise = draft.exercise
            item.supersetGroup = draft.superset
            created.append(item)
        }
        target.items = created
        context.saveReportingErrors()
        dismiss()
    }

    private func delete() {
        guard let routine else { return }
        let modelContext = context
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            modelContext.delete(routine)
            modelContext.saveReportingErrors()
        }
    }
}
