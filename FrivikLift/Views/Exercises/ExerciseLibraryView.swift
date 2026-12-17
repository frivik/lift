import SwiftUI
import SwiftData

struct ExerciseLibraryView: View {
    @Query(sort: \Exercise.name) private var exercises: [Exercise]
    @State private var search = ""
    @State private var muscle: Muscle?
    @State private var equipment: Equipment?
    @State private var favoritesOnly = false
    @State private var showEditor = false

    private var filtered: [Exercise] {
        exercises
            .filter { exercise in
                (muscle == nil || exercise.muscle == muscle)
                    && (equipment == nil || exercise.equipment == equipment)
                    && (!favoritesOnly || exercise.isFavorite)
                    && exercise.matches(search)
            }
            .sorted { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending }
    }

    private var hasExtraFilters: Bool { equipment != nil || favoritesOnly }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    MuscleFilterBar(selection: $muscle)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
                .listSectionSpacing(.compact)
                let items = filtered
                if items.isEmpty {
                    if search.isEmpty {
                        ContentUnavailableView("No matching exercises", systemImage: "line.3.horizontal.decrease.circle", description: Text("Try removing a filter."))
                    } else {
                        ContentUnavailableView.search(text: search)
                    }
                } else if muscle == nil && search.isEmpty {
                    ForEach(Muscle.allCases) { group in
                        let groupItems = items.filter { $0.muscle == group }
                        if !groupItems.isEmpty {
                            Section(group.name) {
                                ForEach(groupItems) { row($0) }
                            }
                        }
                    }
                } else {
                    Section(Fmt.exercises(items.count)) {
                        ForEach(items) { row($0) }
                    }
                }
            }
            .searchable(text: $search, prompt: "Search \(exercises.count) exercises")
            .navigationTitle("Exercises")
            .navigationDestination(for: Exercise.self) { exercise in
                ExerciseDetailView(exercise: exercise)
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Picker("Equipment", selection: $equipment) {
                            Text("All equipment").tag(Equipment?.none)
                            ForEach(Equipment.allCases) { item in
                                Text(item.name).tag(Equipment?.some(item))
                            }
                        }
                        Toggle("Favorites only", isOn: $favoritesOnly)
                    } label: {
                        Image(systemName: hasExtraFilters ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                    }
                    .accessibilityLabel("Filter")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showEditor = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("New exercise")
                }
            }
            .sheet(isPresented: $showEditor) {
                ExerciseEditorView(exercise: nil)
            }
        }
    }

    private func row(_ exercise: Exercise) -> some View {
        NavigationLink(value: exercise) {
            ExerciseRow(exercise: exercise)
        }
    }
}

struct ExerciseRow: View {
    let exercise: Exercise

    var body: some View {
        HStack(spacing: 12) {
            ExerciseIcon(exercise: exercise)
            VStack(alignment: .leading, spacing: 2) {
                Text(exercise.displayName)
                    .font(.body.weight(.medium))
                Text(exercise.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if exercise.isCustom {
                Text("Custom")
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color(uiColor: .tertiarySystemFill), in: Capsule())
                    .foregroundStyle(.secondary)
            }
            if exercise.isFavorite {
                Image(systemName: "star.fill")
                    .font(.caption)
                    .foregroundStyle(.yellow)
                    .accessibilityLabel("Favorite")
            }
        }
    }
}
