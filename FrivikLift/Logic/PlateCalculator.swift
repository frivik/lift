import Foundation

/// Works out which plates to load on each side of a bar. All values in the display unit.
enum PlateCalculator {
    struct Result: Equatable {
        /// Plates for one side, heaviest first.
        let perSide: [Double]
        /// The total actually loaded (bar + both sides).
        let total: Double
        /// What couldn't be loaded with the available plates (0 when exact).
        var remainder: Double

        var isExact: Bool { abs(remainder) < 0.001 }
    }

    /// Greedy fill from the heaviest plate, which is optimal for standard plate sets.
    /// Assumes an unlimited number of each plate.
    static func solve(target: Double, bar: Double, plates: [Double]) -> Result {
        guard target > bar else {
            return Result(perSide: [], total: bar, remainder: max(0, target - bar))
        }
        var side = (target - bar) / 2
        var loaded: [Double] = []
        for plate in plates.filter({ $0 > 0 }).sorted(by: >) {
            while side >= plate - 0.0001 {
                loaded.append(plate)
                side -= plate
            }
        }
        let total = bar + 2 * loaded.reduce(0, +)
        return Result(perSide: loaded, total: total, remainder: max(0, target - total))
    }
}
