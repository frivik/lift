import SwiftUI

/// The only heading of the active exercise. Warm-ups do not advance working-set progress.
struct CurrentExerciseBar: View {
    let entry: WorkoutExercise
    let current: SetEntry

    var body: some View {
        let working = entry.orderedSets.filter { !$0.isWarmup }
        VStack(alignment: .leading, spacing: 4) {
            Text(entry.exercise?.displayName ?? String(localized: "Exercise"))
                .font(.title3.bold())
                .foregroundStyle(Color.primary)
            if current.isWarmup {
                Text("Now: warm-up")
            } else if let index = working.firstIndex(of: current) {
                Text("Set \(index + 1) of \(working.count)")
            }
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(Theme.accent)
    }
}
