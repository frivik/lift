import SwiftUI
import Charts

struct MuscleMap: View {
    let sets: [Muscle: Double]
    let workouts: [Workout]
    @State private var selected: Muscle = .chest
    @State private var expanded = false
    @AppStorage("muscleTargets") private var targets = Data()

    private var goals: [String: Int] {
        (try? JSONDecoder().decode([String: Int].self, from: targets)) ?? [:]
    }

    private func goal(_ muscle: Muscle) -> Int { goals[muscle.rawValue] ?? 10 }

    private func color(_ muscle: Muscle) -> Color {
        let ratio = (sets[muscle] ?? 0) / Double(goal(muscle))
        if ratio == 0 { return Color.secondary.opacity(0.23) }
        return ratio >= 1 ? .green : Theme.accent.opacity(0.4 + 0.6 * ratio)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Weekly sets per muscle").font(.headline)
            Text("Last 7 days · primary 1 · secondary ½").font(.caption).foregroundStyle(.secondary)
            HStack {
                figure(back: false)
                figure(back: true)
            }.frame(height: 236)
            HStack {
                Label("In progress", systemImage: "circle.fill").foregroundStyle(Theme.accent)
                Label("Goal reached", systemImage: "circle.fill").foregroundStyle(.green)
            }.font(.caption)
            Divider()
            Picker("Muscle", selection: $selected) {
                ForEach(Muscle.allCases) { Text($0.name).tag($0) }
            }.pickerStyle(.menu)
            Stepper(value: Binding(get: { goal(selected) }, set: { newValue in
                var values = goals
                values[selected.rawValue] = newValue
                if let data = try? JSONEncoder().encode(values) { targets = data }
            }), in: 1...50) {
                Text("Weekly goal") + Text("  \(Fmt.number(sets[selected] ?? 0, maxFractionDigits: 1)) / \(goal(selected))").bold()
            }
            MuscleHistory(muscle: selected, workouts: workouts)
            DisclosureGroup("All muscles", isExpanded: $expanded) {
                ForEach(Muscle.allCases) { muscle in
                    Button {
                        selected = muscle
                        expanded = false
                    } label: {
                        HStack {
                            Circle().fill(color(muscle)).frame(width: 10, height: 10)
                            Text(muscle.name)
                            Spacer()
                            Text("\(Fmt.number(sets[muscle] ?? 0, maxFractionDigits: 1)) / \(goal(muscle))")
                        }.font(.subheadline).padding(.vertical, 5).foregroundStyle(.primary)
                    }
                }
            }
        }.card()
    }

    // One half of the silhouette, mirrored around x = 50.
    private func figure(back: Bool) -> some View {
        let regions = back ? Region.back : Region.front
        return GeometryReader { proxy in
            let scale = min(proxy.size.width / 100, proxy.size.height / 200)
            ZStack {
                Ellipse().fill(.secondary.opacity(0.2)).frame(width: 17*scale, height: 21*scale)
                    .position(x: 50*scale, y: 11*scale)
                ForEach(regions) { region in
                    let shape = region.path(scale)
                    shape.fill(color(region.id))
                        .overlay(shape.stroke(selected == region.id ? Color.primary : Color(uiColor: .secondarySystemGroupedBackground),
                                              style: StrokeStyle(lineWidth: selected == region.id ? 1.6 : 1, lineJoin: .round)))
                        .contentShape(shape)
                        .onTapGesture { selected = region.id }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(region.id.name)
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction { selected = region.id }
                }
            }.frame(width: scale*100, height: scale*200)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

private struct Region: Identifiable {
    let id: Muscle
    let points: [CGFloat]
    init(_ id: Muscle, _ points: [CGFloat]) { self.id = id; self.points = points }

    func path(_ scale: CGFloat) -> Path {
        Path { path in
            for sign: CGFloat in [-1, 1] {
                for i in stride(from: 0, to: points.count, by: 2) {
                    let p = CGPoint(x: (50 + sign * (points[i] - 50)) * scale, y: points[i+1] * scale)
                    if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
                }
                path.closeSubpath()
            }
        }
    }

    static let limbs = [
        Region(.forearms, [79,66,86,63,90,75,94,97,89,99,79,79]),
        Region(.calves, [56,151,72,148,74,164,68,190,61,195,57,191,59,180,55,164])
    ]
    static let front = limbs + [
        Region(.frontDelts, [65,29,76,30,82,37,83,47,74,43]),
        Region(.chest, [50,29,56,24,65,29,74,43,69,53,56,55,50,51]),
        Region(.biceps, [74,43,83,47,86,63,79,66,73,55]),
        Region(.abs, [50,51,59,56,58,87,50,99]),
        Region(.obliques, [59,55,71,52,66,76,70,88,58,87]),
        Region(.adductors, [50,99,58,87,62,107,53,132]),
        Region(.quads, [58,87,70,88,76,113,72,148,56,151,53,132,62,107])
    ]
    static let back = limbs + [
        Region(.traps, [50,23,56,21,59,25,70,29,50,51]),
        Region(.rearDelts, [70,29,77,31,82,37,83,47,72,42,64,36]),
        Region(.triceps, [72,42,83,47,86,63,79,66,73,56]),
        Region(.upperBack, [50,51,64,36,72,42,72,52,55,61,50,58]),
        Region(.lats, [55,61,72,52,66,77,60,82]),
        Region(.lowerBack, [50,58,55,61,60,82,66,77,69,89,50,94]),
        Region(.glutes, [50,94,69,89,75,108,66,115,53,113,50,107]),
        Region(.hamstrings, [53,113,66,115,75,108,72,148,56,151])
    ]
}

private struct MuscleHistory: View {
    let muscle: Muscle
    let workouts: [Workout]

    private var entries: [WorkoutExercise] {
        workouts.flatMap(\.allExercises).filter {
            guard let e = $0.exercise, !$0.completedWorkingSets.isEmpty else { return false }
            return e.muscle == muscle || e.secondary.contains(muscle)
        }
    }

    var body: some View {
        let recent = entries
        let counts = recent.compactMap { $0.exercise?.displayName }
        let top = Dictionary(grouping: counts, by: { $0 }).sorted { $0.value.count > $1.value.count }
        let weeks = (0..<6).map { offset in
            Calendar.current.date(byAdding: .day, value: -7 * offset, to: Date.now) ?? .now
        }
        VStack(alignment: .leading, spacing: 6) {
            if let date = recent.first?.workout?.startedAt {
                Text("Last done \(Text(date, format: .relative(presentation: .named)))")
                Text(top.prefix(3).map { $0.key }.joined(separator: " · ")).foregroundStyle(.secondary)
                Chart(weeks.reversed(), id: \.self) { date in
                    let count = TrainingAnalytics.weeklyHardSets(workouts, now: date)[muscle] ?? 0
                    BarMark(x: .value("Week", date, unit: .day), y: .value("Sets", count))
                        .foregroundStyle(Theme.accent).cornerRadius(3)
                }.frame(height: 85)
            } else {
                Text("Not done yet").foregroundStyle(.secondary)
            }
        }.font(.caption)
    }
}
