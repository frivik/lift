import SwiftUI

/// Stays at the top of the workout while you go through the sets of one exercise:
/// its name, the advice for today and a strip of its sets (done, now, still to do).
struct CurrentExerciseBar: View {
    let entry: WorkoutExercise
    let current: SetEntry
    let recommendation: Recommendation?
    let unit: WeightUnit
    let onTap: () -> Void

    private var loadType: LoadType { entry.exercise?.loadType ?? .weight }

    var body: some View {
        let sets = entry.orderedSets
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    if let exercise = entry.exercise {
                        ExerciseIcon(exercise: exercise, size: 32)
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(entry.exercise?.displayName ?? String(localized: "Exercise"))
                            .font(.headline)
                            .foregroundStyle(Color.primary)
                            .lineLimit(1)
                        if let recommendation {
                            HStack(spacing: 4) {
                                Image(systemName: recommendation.symbol)
                                    .foregroundStyle(recommendation.tint)
                                Text(verbatim: "\(recommendation.headline) · \(recommendation.summary(unit: unit))")
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.85)
                            }
                            .font(.caption)
                        }
                    }
                    Spacer(minLength: 4)
                    Text(progress(sets))
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        if let letter = entry.workout?.supersetLetter(of: entry) {
                            Text("Superset \(letter)")
                                .font(.caption2.weight(.bold))
                                .textCase(.uppercase)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(Theme.accent.opacity(0.15), in: Capsule())
                                .foregroundStyle(Theme.accent)
                        }
                        ForEach(Array(sets.enumerated()), id: \.element.persistentModelID) { index, item in
                            setChip(item, label: SetSuggestions.label(for: index, in: sets))
                        }
                    }
                }
                .scrollDisabled(sets.count < 5)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(.bar)
        .overlay(alignment: .bottom) { Divider() }
        .accessibilityElement(children: .combine)
        .accessibilityHint("Shows the current set")
    }

    /// "2/3": working sets done out of all working sets.
    private func progress(_ sets: [SetEntry]) -> String {
        let working = sets.filter { !$0.isWarmup }
        return "\(working.filter(\.isCompleted).count)/\(working.count)"
    }

    private func setChip(_ item: SetEntry, label: String) -> some View {
        let isCurrent = item.persistentModelID == current.persistentModelID
        return HStack(spacing: 4) {
            Text(label)
                .font(.caption2.weight(.bold))
                .foregroundStyle(item.isWarmup ? Color.orange : Color.secondary)
            if item.isCompleted {
                Text(result(item))
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
            } else if isCurrent {
                Text("Now")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.accent)
            } else {
                Text(verbatim: "–")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background {
            Capsule().fill(item.isCompleted ? Color.green.opacity(0.16) : Color(uiColor: .tertiarySystemFill))
        }
        .overlay {
            if isCurrent { Capsule().strokeBorder(Theme.accent, lineWidth: 1.5) }
        }
    }

    /// "72.5×6", "+10×8", "−20×8" or "12" (bodyweight only), in the user's unit.
    private func result(_ item: SetEntry) -> String {
        let reps = "\(item.reps)"
        guard item.weightKg > 0 else { return reps }
        let weight = Fmt.number(unit.fromKg(item.weightKg))
        switch loadType {
        case .weight: return "\(weight)×\(reps)"
        case .bodyweight: return "+\(weight)×\(reps)"
        case .assisted: return "−\(weight)×\(reps)"
        }
    }
}
