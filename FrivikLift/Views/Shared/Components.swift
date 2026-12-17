import SwiftUI
import UIKit

enum Theme {
    // Colours from the app icon: the sunrise sky (accent) and the headlands of the bay (plum).
    static let plum = Color(red: 0.18, green: 0.078, blue: 0.188)            // 2E1430
    static var workoutGradient: LinearGradient {
        LinearGradient(colors: [Color(red: 0.353, green: 0.118, blue: 0.235), plum],   // 5A1E3C → 2E1430
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    static let accent = Color(red: 1.00, green: 0.478, blue: 0.271)          // FF7A45
    static let accentSecondary = Color(red: 1.00, green: 0.655, blue: 0.369) // FFA75E, towards the icon's gold FFC56E
    static var gradient: LinearGradient {
        LinearGradient(colors: [accent, accentSecondary], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    static let cardRadius: CGFloat = 20
}

struct CardModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(16)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
    }
}

extension View {
    func card() -> some View { modifier(CardModifier()) }
}

@MainActor
func dismissKeyboard() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}

struct StatTile: View {
    let title: LocalizedStringKey
    let value: String
    let symbol: String
    var tint: Color = Theme.accent

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(tint)
            Text(value)
                .font(.system(.title2, design: .rounded, weight: .bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}

/// Rounded tile with the exercise's movement pattern, tinted by body region.
struct ExerciseIcon: View {
    let pattern: MovementPattern
    let muscle: Muscle
    var size: CGFloat = 40

    init(exercise: Exercise, size: CGFloat = 40) {
        self.pattern = exercise.pattern
        self.muscle = exercise.muscle
        self.size = size
    }

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
            .fill(muscle.region.color.gradient)
            .frame(width: size, height: size)
            .overlay {
                Image(systemName: pattern.symbol)
                    .font(.system(size: size * 0.46, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .accessibilityHidden(true)
    }
}

/// A row of plates as they sit on one side of the bar (heaviest nearest the middle).
struct PlateStackView: View {
    let plates: [Double]
    let unit: WeightUnit

    var body: some View {
        HStack(spacing: 2) {
            Capsule()
                .fill(Color.secondary.opacity(0.5))
                .frame(width: 26, height: 10)
            ForEach(Array(plates.enumerated()), id: \.offset) { _, plate in
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(color(for: plate))
                    .frame(width: max(10, min(18, 8 + plate / 3)), height: height(for: plate))
            }
            Capsule()
                .fill(Color.secondary.opacity(0.5))
                .frame(width: 30, height: 8)
        }
        .frame(height: 96)
        .accessibilityElement()
        .accessibilityLabel(Text("Per side: \(plates.map { Fmt.number($0) }.formatted(.list(type: .and)))"))
    }

    private func height(for plate: Double) -> CGFloat {
        let kg = unit.toKg(plate)
        return CGFloat(28 + min(kg, 25) / 25 * 66)
    }

    /// Roughly the competition colour coding.
    private func color(for plate: Double) -> Color {
        switch unit.toKg(plate) {
        case 22...: .red
        case 17...: .blue
        case 12...: .yellow
        case 7...: .green
        case 4...: Color(white: 0.85)
        default: Color(white: 0.55)
        }
    }
}

struct MuscleFilterBar: View {
    @Binding var selection: Muscle?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip(Text("All"), isOn: selection == nil, color: Theme.accent) { selection = nil }
                ForEach(Muscle.allCases) { muscle in
                    chip(Text(muscle.name), isOn: selection == muscle, color: muscle.region.color) {
                        selection = selection == muscle ? nil : muscle
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
        }
    }

    private func chip(_ title: Text, isOn: Bool, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            title
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(isOn ? AnyShapeStyle(color) : AnyShapeStyle(Color(uiColor: .tertiarySystemFill)), in: Capsule())
                .foregroundStyle(isOn ? Color.white : Color.primary)
        }
        .buttonStyle(.plain)
    }
}

struct RecommendationCard: View {
    let recommendation: Recommendation
    let unit: WeightUnit

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: recommendation.symbol)
                    .font(.title2)
                    .foregroundStyle(recommendation.tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Next session")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .textCase(.uppercase)
                    Text(recommendation.headline)
                        .font(.headline)
                }
                Spacer()
            }
            Text(recommendation.summary(unit: unit))
                .font(.title3.weight(.semibold))
                .monospacedDigit()
            Text(recommendation.reason)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}

/// A text field bound to a number that commits on every keystroke
/// (unlike `TextField(value:format:)`, which only commits on submit,
/// and number pads have no return key). Accepts "," or "." as decimal separator.
struct NumberField: View {
    @Binding var value: Double
    let placeholder: String
    let allowsDecimal: Bool

    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        TextField(placeholder, text: $text)
            .keyboardType(allowsDecimal ? .decimalPad : .numberPad)
            .multilineTextAlignment(.center)
            .font(.body.weight(.semibold))
            .monospacedDigit()
            .focused($focused)
            .padding(.vertical, 6)
            .background(Color(uiColor: .tertiarySystemFill), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .onAppear { text = Self.format(value) }
            .onChange(of: text) { _, newValue in
                let normalized = newValue.replacingOccurrences(of: ",", with: ".")
                if normalized.isEmpty {
                    if value != 0 { value = 0 }
                } else if let parsed = Double(normalized), parsed.isFinite, parsed != value {
                    value = parsed
                }
            }
            .onChange(of: value) { _, newValue in
                if !focused { text = Self.format(newValue) }
            }
            .onChange(of: focused) { _, isFocused in
                if !isFocused { text = Self.format(value) }
            }
    }

    static func format(_ value: Double) -> String {
        value == 0 ? "" : Fmt.number(value)
    }
}
