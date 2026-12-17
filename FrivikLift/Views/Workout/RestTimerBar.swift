import SwiftUI

/// The expanded break replaces the logging form. The compact version leaves it editable.
struct RestTimerBar: View {
    let timer: RestTimer
    let next: String?
    let compact: Bool
    let toggle: () -> Void
    let finish: () -> Void

    var body: some View {
        if let start = timer.startDate, let end = timer.endDate {
            if compact {
                HStack(spacing: 12) {
                    Button(action: toggle) {
                        HStack(spacing: 8) {
                            Image(systemName: "chevron.up")
                            Text(timerInterval: start...end, countsDown: true)
                                .font(.title3.bold()).monospacedDigit()
                                .frame(width: 82)
                        }
                    }.accessibilityLabel("Rest timer")
                    ProgressView(timerInterval: start...end, countsDown: true) { EmptyView() } currentValueLabel: { EmptyView() }
                        .tint(Theme.accent)
                    Button("Skip") { timer.stop() }.buttonStyle(.bordered)
                }
                .padding(.horizontal, 18).padding(.vertical, 6)
                .background(.bar)
            } else {
                RestBreak(start: start, end: end, result: timer.lastResult, next: next,
                          base: timer.baseSeconds, adjustment: timer.adjustment,
                          rating: timer.smart ? timer.rir : nil, adjust: timer.adjust,
                          skip: timer.stop, minimize: toggle, finish: finish)
            }
        }
    }
}

struct RestBreak: View {
    let start: Date
    let end: Date
    let result: String?
    let next: String?
    let base: Int
    let adjustment: Int
    let rating: Int?
    let adjust: (TimeInterval) -> Void
    let skip: () -> Void
    let minimize: () -> Void
    let finish: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title2).foregroundStyle(.green)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Set complete").font(.headline)
                        if let result { Text(result).font(.subheadline).foregroundStyle(.secondary) }
                    }
                    Spacer()
                    Button(action: minimize) {
                        Image(systemName: "chevron.down").frame(width: 44, height: 44)
                            .background(Color.secondary.opacity(0.10), in: Circle())
                    }.accessibilityLabel("Minimize rest timer")
                }.padding(.horizontal, 4)

                if let next {
                    VStack(spacing: 18) {
                        HStack {
                            VStack(alignment: .leading, spacing: 5) {
                                Text("Rest").font(.headline).foregroundStyle(.white.opacity(0.8))
                                Text(timerInterval: start...end, countsDown: true)
                                    .monospacedDigit().font(.system(size: 58, weight: .bold, design: .rounded))
                                    .lineLimit(1).minimumScaleFactor(0.5)
                            }
                            // The sun rises over the bay as the rest runs out.
                            TimelineView(.periodic(from: start, by: 1)) { timeline in
                                BayTile(time: .sunrise, rise: restProgress(at: timeline.date), size: 96)
                            }
                        }
                        ProgressView(timerInterval: start...end, countsDown: true) {
                            EmptyView()
                        } currentValueLabel: { EmptyView() }
                        .tint(Theme.accentSecondary)
                        .background(.white.opacity(0.15), in: Capsule())
                        if let rating {
                            HStack {
                                Label("RIR \(RIRTrack.label(rating))", systemImage: "sparkles")
                                Spacer()
                                Text(verbatim: "\(Fmt.clock(seconds: base))  \(adjustment >= 0 ? "+" : "−") \(abs(adjustment)) s")
                            }
                            .font(.subheadline.bold()).monospacedDigit().foregroundStyle(.white.opacity(0.85))
                        }
                        HStack(spacing: 12) {
                            timeButton("−15", seconds: -15)
                            timeButton("+15", seconds: 15)
                        }
                    }
                    .foregroundStyle(.white)
                    .padding(22)
                    .background(Theme.workoutGradient, in: RoundedRectangle(cornerRadius: 26))
                    HStack {
                        Image(systemName: "arrow.right.circle.fill").font(.title2).foregroundStyle(Theme.accent)
                        Text("Next: \(next)").font(.headline).monospacedDigit()
                        Spacer(minLength: 0)
                    }.card()
                    Button(action: skip) {
                        Label("Skip", systemImage: "forward.end.fill")
                            .font(.headline).foregroundStyle(Theme.plum)
                            .frame(maxWidth: .infinity, minHeight: 54)
                            .background(Theme.gradient, in: RoundedRectangle(cornerRadius: 18))
                    }.buttonStyle(.plain)
                } else {
                    BayTile(time: .sunrise, sparkles: true, size: 132)
                    Text("All sets complete").font(.title2.bold())
                    Button("Finish Workout", action: finish).buttonStyle(.borderedProminent).controlSize(.large)
                    Button("Keep Training", action: skip)
                }
            }.padding(20)
        }.background(Color(uiColor: .systemGroupedBackground))
    }

    private func restProgress(at date: Date) -> Double {
        let total = end.timeIntervalSince(start)
        guard total > 0 else { return 1 }
        return min(1, max(0, date.timeIntervalSince(start) / total))
    }

    private func timeButton(_ title: LocalizedStringKey, seconds: TimeInterval) -> some View {
        Button { adjust(seconds) } label: {
            Text(title).font(.headline).frame(maxWidth: .infinity, minHeight: 46)
                .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(seconds < 0 ? Text("Subtract 15 seconds") : Text("Add 15 seconds"))
    }
}
