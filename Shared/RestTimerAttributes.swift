#if os(iOS)
import ActivityKit
import Foundation

/// The rest timer shown on the Lock Screen and in the Dynamic Island.
/// Shared by the app (which starts it) and the widget extension (which draws it).
struct RestTimerAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var startDate: Date
        var endDate: Date
    }

    /// What comes next, e.g. "Back Squat".
    var title: String
}
#endif
