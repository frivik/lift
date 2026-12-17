import Foundation

enum DataExporter {
    /// CSV of every completed set. Numbers always use "." as the decimal separator.
    static func csv(for workouts: [Workout]) -> String {
        var lines = ["date,workout,exercise,load_type,set,warmup,entered_kg,load_kg,reps,rir,estimated_1rm_kg,body_weight_kg,note"]
        let dateFormatter = ISO8601DateFormatter()
        for workout in workouts.sorted(by: { $0.startedAt < $1.startedAt }) {
            for entry in workout.orderedExercises {
                let completed = entry.orderedSets.filter(\.isCompleted)
                for (index, item) in completed.enumerated() {
                    lines.append([
                        dateFormatter.string(from: workout.startedAt),
                        quote(workout.name),
                        quote(entry.exercise?.name ?? "Unknown"),
                        entry.exercise?.loadType.rawValue ?? "weight",
                        "\(index + 1)",
                        item.isWarmup ? "yes" : "no",
                        String(format: "%.2f", item.weightKg),
                        String(format: "%.2f", item.effectiveLoadKg),
                        "\(item.reps)",
                        item.rir.map { "\($0)" } ?? "",
                        String(format: "%.1f", item.estimatedOneRepMax),
                        item.bodyWeightKg.map { String(format: "%.1f", $0) } ?? "",
                        index == 0 ? quote(entry.notes) : "",
                    ].joined(separator: ","))
                }
            }
        }
        return lines.joined(separator: "\n") + "\n"
    }

    static func writeCSV(for workouts: [Workout]) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Frivik-Lift-Export.csv")
        try csv(for: workouts).write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    private static func quote(_ text: String) -> String {
        "\"" + text.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
