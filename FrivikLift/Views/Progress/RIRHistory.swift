import SwiftUI
import Charts

struct RIRComparison: View {
    let track: RIRTrack
    let unit: WeightUnit

    var showLoad = true

    var body: some View {
        if let last = track.points.last, let previous = track.points.dropLast().last {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    if last.rir > previous.rir {
                        Label("More reps in reserve", systemImage: "arrow.up.right").foregroundStyle(.teal)
                    } else if last.rir < previous.rir {
                        Label("Fewer reps in reserve", systemImage: "arrow.down.right")
                    } else {
                        Label("Same reserve", systemImage: "equal")
                    }
                    Spacer()
                    Text(verbatim: "RIR \(RIRTrack.label(previous.rir)) → \(RIRTrack.label(last.rir))")
                        .monospacedDigit().font(.system(.subheadline, design: .rounded).bold())
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(Color.secondary.opacity(0.10), in: Capsule())
                }.font(.subheadline.weight(.semibold))
                if showLoad {
                    HStack {
                        Text("Set")
                        Text(verbatim: "\(track.id.index + 1) · \(track.title(unit))")
                    }
                }
                HStack {
                    Text(previous.date, format: .dateTime.day().month().year())
                    Image(systemName: "arrow.right")
                    Text(last.date, format: .dateTime.day().month().year())
                }.foregroundStyle(.secondary)
            }.font(.caption).padding(.vertical, 4)
        }
    }
}

struct RIRHistory: View {
    let sessions: [SessionSummary]
    let unit: WeightUnit
    @State private var cursor: Date?
    @State private var choice: RIRTrack.Key?

    var body: some View {
        let tracks = RIRTrack.series(sessions)
        VStack(alignment: .leading, spacing: 12) {
            Label("RIR history", systemImage: "chart.xyaxis.line")
                .font(.title3.bold()).labelStyle(.titleAndIcon)
            if let track = tracks.first(where: { $0.id == choice }) ?? tracks.first {
                if tracks.count > 1 {
                    Picker("Set", selection: Binding(get: { track.id }, set: { choice = $0 })) {
                        ForEach(tracks) { series in
                            Text(verbatim: "#\(series.id.index+1) · \(series.title(unit))").tag(series.id)
                        }
                    }.pickerStyle(.menu)
                }
                RIRComparison(track: track, unit: unit, showLoad: tracks.count == 1)
                plot(track)
                    .onChange(of: track.id) { cursor = nil }
            }
            Text("Same working set, weight and reps. Only logged RIR values count. Higher means more reps left.")
                .font(.caption).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading).card()
    }

    private func plot(_ track: RIRTrack) -> some View {
        let points = Array(track.points.suffix(12))
        let focus = cursor.flatMap { date in
            points.min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) }
        } ?? points.last
        return VStack(spacing: 8) {
            if let focus {
                HStack {
                    Text(focus.date, format: .dateTime.day().month(.wide).year())
                    Spacer()
                    Text("RIR \(RIRTrack.label(focus.rir))").bold().monospacedDigit()
                }
                .font(.caption).foregroundStyle(.secondary)
                .accessibilityElement(children: .combine)
            }
            Chart {
                ForEach(points) { point in
                    AreaMark(x: .value("Date", point.date), y: .value("RIR", point.rir))
                        .foregroundStyle(LinearGradient(colors: [Theme.accent.opacity(0.33), Theme.accent.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                        .accessibilityHidden(true)
                    LineMark(x: .value("Date", point.date), y: .value("RIR", point.rir))
                        .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                        .foregroundStyle(Theme.accent)
                    PointMark(x: .value("Date", point.date), y: .value("RIR", point.rir))
                        .symbolSize(point.date == focus?.date ? 100 : 38)
                        .foregroundStyle(Theme.accent)
                        .accessibilityLabel(Text(point.date, format: .dateTime.day().month().year()))
                        .accessibilityValue(Text("RIR \(RIRTrack.label(point.rir))"))
                }
                if let focus, cursor != nil {
                    RuleMark(x: .value("Date", focus.date))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 4]))
                        .foregroundStyle(.secondary)
                }
            }
            .chartXSelection(value: $cursor)
            .chartXScale(range: .plotDimension(padding: 10))
            .chartYScale(domain: 0...5, range: .plotDimension(padding: 10))
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 3)) {
                    AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                }
            }
            .chartYAxis {
                AxisMarks(values: Array(0...5)) { value in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.6, dash: [3, 4]))
                    AxisValueLabel {
                        if let n = value.as(Int.self) { Text(RIRTrack.label(n)) }
                    }
                }
            }
            .frame(height: 164)
        }
        .padding(12)
        .background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 16))
    }
}
