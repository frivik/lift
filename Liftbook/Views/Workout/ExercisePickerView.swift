import SwiftUI
import SwiftData

struct ExercisePickerView: View {
    let onAdd: ([Exercise]) -> Void

    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Exercise.name) private var exercises: [Exercise]
    @State private var search = ""
    @State private var muscle: Muscle?
    @State private var selected: [Exercise] = []
    @State private var showEditor = false

    private var filtered: [Exercise] {
        exercises
            .filter { (muscle == nil || $0.muscle == muscle) && $0.matches(search) }
            .sorted { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending }
    }

    private var recent: [Exercise] {
        let dated = exercises.compactMap { exercise in exercise.lastPerformed.map { (exercise, $0) } }
        return dated.sorted { $0.1 > $1.1 }.prefix(8).map(\.0)
    }

    var body: some View {
        NavigationStack {
            List {
                if search.isEmpty && muscle == nil {
                    let recentItems = recent
                    if !recentItems.isEmpty {
                        Section("Recent") {
                            ForEach(recentItems) { row($0) }
                        }
                    }
                    let favorites = exercises.filter(\.isFavorite)
                    if !favorites.isEmpty {
                        Section("Favorites") {
                            ForEach(favorites) { row($0) }
                        }
                    }
                }
                let items = filtered
                if items.isEmpty {
                    ContentUnavailableView.search(text: search)
                } else {
                    Section(muscle?.name ?? String(localized: "All Exercises")) {
                        ForEach(items) { row($0) }
                    }
                }
                Section {
                    Button {
                        showEditor = true
                    } label: {
                        Label("Create Custom Exercise", systemImage: "plus.square.dashed")
                    }
                }
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                MuscleFilterBar(selection: $muscle)
                    .background(.bar)
            }
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search exercises")
            .navigationTitle("Add Exercises")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        onAdd(selected)
                        dismiss()
                    } label: {
                        selected.isEmpty ? Text("Add") : Text("Add (\(selected.count))")
                    }
                    .fontWeight(.semibold)
                    .disabled(selected.isEmpty)
                }
            }
            .sheet(isPresented: $showEditor) {
                ExerciseEditorView(exercise: nil)
            }
        }
    }

    private func row(_ exercise: Exercise) -> some View {
        let isSelected = selected.contains { $0.persistentModelID == exercise.persistentModelID }
        return Button {
            if isSelected {
                selected.removeAll { $0.persistentModelID == exercise.persistentModelID }
            } else {
                selected.append(exercise)
            }
        } label: {
            HStack(spacing: 12) {
                ExerciseIcon(exercise: exercise, size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(exercise.displayName)
                        .foregroundStyle(.primary)
                    Text(exercise.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if let position = selected.firstIndex(where: { $0.persistentModelID == exercise.persistentModelID }) {
                    Text("\(position + 1)")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(width: 24, height: 24)
                        .background(Theme.accent, in: Circle())
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
