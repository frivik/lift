import ActivityKit
import SwiftUI
import WidgetKit

@main
struct FrivikLiftWidgetsBundle: WidgetBundle {
    var body: some Widget {
        RestTimerLiveActivity()
    }
}

private let accent = Color(red: 1.00, green: 0.478, blue: 0.271)  // FF7A45, the icon's sunrise sky

/// Rest countdown on the Lock Screen and in the Dynamic Island. The countdown text and
/// progress bar are rendered by the system from the end date, so they stay accurate
/// while the app is suspended. Once the end date passes, the activity turns stale and
/// shows "Rest over".
struct RestTimerLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RestTimerAttributes.self) { context in
            LockScreenView(context: context)
                .activityBackgroundTint(Color(red: 0.18, green: 0.078, blue: 0.188).opacity(0.85))  // the icon's headland plum
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label("Rest", systemImage: "timer")
                        .font(.headline)
                        .foregroundStyle(accent)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    countdown(context)
                        .font(.title2.weight(.bold))
                        .monospacedDigit()
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: 90, alignment: .trailing)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Next: \(context.attributes.title)")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        progress(context)
                    }
                }
            } compactLeading: {
                Image(systemName: "timer")
                    .foregroundStyle(accent)
            } compactTrailing: {
                countdown(context)
                    .monospacedDigit()
                    .frame(maxWidth: 44)
                    .foregroundStyle(accent)
            } minimal: {
                Image(systemName: "timer")
                    .foregroundStyle(accent)
            }
            .keylineTint(accent)
        }
    }
}

private struct LockScreenView: View {
    let context: ActivityViewContext<RestTimerAttributes>

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: context.isStale ? "checkmark.circle.fill" : "timer")
                .font(.title)
                .foregroundStyle(accent)
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    (context.isStale ? Text("Rest over") : Text("Resting"))
                        .font(.headline)
                        .foregroundStyle(.white)
                    Spacer()
                    countdown(context)
                        .font(.title2.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: 100, alignment: .trailing)
                }
                Text("Next: \(context.attributes.title)")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.7))
                    .lineLimit(1)
                progress(context)
            }
        }
        .padding(16)
    }
}

@ViewBuilder
private func countdown(_ context: ActivityViewContext<RestTimerAttributes>) -> some View {
    let state = context.state
    if context.isStale || state.endDate <= .now {
        Text("Go!")
    } else {
        Text(timerInterval: state.startDate...state.endDate, countsDown: true)
    }
}

@ViewBuilder
private func progress(_ context: ActivityViewContext<RestTimerAttributes>) -> some View {
    let state = context.state
    if context.isStale || state.endDate <= .now {
        ProgressView(value: 1)
            .tint(accent)
    } else {
        ProgressView(timerInterval: state.startDate...state.endDate, countsDown: true) {
            EmptyView()
        } currentValueLabel: {
            EmptyView()
        }
        .tint(accent)
    }
}
