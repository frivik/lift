import SwiftUI
import SwiftData

/// All routines, in rotation order. Reorder to change the rotation.
struct RoutinesView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var context

    @Query(sort: \Routine.order) private var routines: [Routine]
    @Query(filter: #Predicate<Workout> { $0.endedAt != nil }, sort: \Workout.startedAt, order: .reverse)
    private var finished: [Workout]

    @State private var editing: Routine?
    @State private var creating = false

    var body: some View {
        let next = RoutineRotation.next(routines: routines, workouts: Array(finished.prefix(50)))
        List {
            Section {
                ForEach(routines) { routine in
                    Button {
                        editing = routine
                    } label: {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(routine.name)
                                        .font(.headline)
                                        .foregroundStyle(Color.primary)
                                    if routine.persistentModelID == next?.persistentModelID {
                                        Text("Up next")
                                            .font(.caption2.weight(.bold))
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(Theme.accent.opacity(0.15), in: Capsule())
                                            .foregroundStyle(Theme.accent)
                                    }
                                }
                                Text(routine.orderedItems.compactMap { $0.exercise?.displayName }.joined(separator: " · "))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
                .onMove(perform: move)
                .onDelete { offsets in
                    for index in offsets { context.delete(routines[index]) }
                    context.saveReportingErrors()
                }
            } footer: {
                Text("Routines rotate in this order: Frivik Lift suggests the one after the routine you did last. Drag to change the order.")
            }
        }
        .navigationTitle("Routines")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    creating = true
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("New routine")
            }
            ToolbarItem(placement: .topBarTrailing) {
                EditButton()
            }
        }
        .overlay {
            if routines.isEmpty {
                ContentUnavailableView("No routines yet", systemImage: "list.bullet.rectangle", description: Text("Create one, or save a finished workout as a routine from History."))
            }
        }
        .sheet(item: $editing) { routine in
            RoutineEditorView(routine: routine)
        }
        .sheet(isPresented: $creating) {
            RoutineEditorView(routine: nil)
        }
    }

    private func move(from source: IndexSet, to destination: Int) {
        var list = routines
        list.move(fromOffsets: source, toOffset: destination)
        for (index, routine) in list.enumerated() {
            routine.order = index
        }
        context.saveReportingErrors()
    }
}
