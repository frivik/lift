import SwiftUI

struct RestTimerBar: View {
    let timer: RestTimer

    var body: some View {
        if let start = timer.startDate, let end = timer.endDate {
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    Image(systemName: "timer")
                        .font(.title3)
                        .foregroundStyle(Theme.accent)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Rest")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(timerInterval: start...end, countsDown: true)
                            .font(.title2.weight(.bold))
                            .monospacedDigit()
                    }
                    Spacer()
                    Button("−15") { timer.adjust(by: -15) }
                        .buttonStyle(.bordered)
                        .accessibilityLabel("Subtract 15 seconds")
                    Button("+15") { timer.adjust(by: 15) }
                        .buttonStyle(.bordered)
                        .accessibilityLabel("Add 15 seconds")
                    Button("Skip") { timer.stop() }
                        .buttonStyle(.borderedProminent)
                }
                .controlSize(.small)
                ProgressView(timerInterval: start...end, countsDown: true) {
                    EmptyView()
                } currentValueLabel: {
                    EmptyView()
                }
                .tint(Theme.accent)
            }
            .padding(14)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .shadow(color: .black.opacity(0.15), radius: 12, y: 4)
            .padding(.horizontal)
            .padding(.bottom, 6)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}
