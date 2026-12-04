import SwiftUI

// Quiet chrome for the puzzle screen. Pure presentation: no game state.
// The board is the visual focus, so stats and actions stay small, borderless
// and neutral; semantic colours keep them readable in both light and dark mode.

/// One line of secondary information: glyph + value + label.
struct GameStatBadge: View {
    let title: LocalizedStringKey
    let value: String
    let systemImage: String
    let reduceMotion: Bool

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: systemImage)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.tertiary)

            Text(value)
                .font(.system(.footnote, design: .rounded, weight: .medium).monospacedDigit())
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .contentTransition(.numericText())
                .animation(motion, value: value)

            Text(title)
                .font(.system(.caption2, design: .rounded))
                .foregroundStyle(.tertiary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(title))
        .accessibilityValue(Text(verbatim: value))
    }

    private var motion: Animation? {
        reduceMotion ? nil : .easeOut(duration: 0.2)
    }
}

/// Press feedback only: a brief dim, no scale, no candy layer.
private struct QuietButtonStyle: ButtonStyle {
    let reduceMotion: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.5 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct GameActionButton: View {
    @Environment(\.isEnabled) private var isEnabled

    let title: LocalizedStringKey
    let systemImage: String
    let reduceMotion: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                    .font(.system(size: 13, weight: .medium))
                Text(title)
                    .font(.system(.footnote, design: .rounded, weight: .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, minHeight: 34)
            .background(Capsule().fill(Color.primary.opacity(0.045)))
            .contentShape(Capsule())
            .opacity(isEnabled ? 1 : 0.5)
        }
        .buttonStyle(QuietButtonStyle(reduceMotion: reduceMotion))
        .accessibilityLabel(Text(title))
    }
}
