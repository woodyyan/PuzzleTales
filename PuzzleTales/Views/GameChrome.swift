import SwiftUI

// Playful, high-contrast chrome for the puzzle screen. Pure presentation: no game state.
// Colours reuse the palette already used by the board and completion confetti.
enum GameTint {
    case blue
    case amber
    case teal
    case pink

    var accent: Color {
        switch self {
        case .blue:
            return Color(red: 120.0 / 255.0, green: 160.0 / 255.0, blue: 235.0 / 255.0)
        case .amber:
            return Color(red: 240.0 / 255.0, green: 178.0 / 255.0, blue: 74.0 / 255.0)
        case .teal:
            return Color(red: 63.0 / 255.0, green: 174.0 / 255.0, blue: 138.0 / 255.0)
        case .pink:
            return Color(red: 240.0 / 255.0, green: 136.0 / 255.0, blue: 168.0 / 255.0)
        }
    }
}

private struct StickerShape: Shape {
    func path(in rect: CGRect) -> Path {
        Path(roundedRect: rect, cornerRadius: 20, style: .continuous)
    }
}

private struct CandyShape: Shape {
    func path(in rect: CGRect) -> Path {
        Path(roundedRect: rect, cornerRadius: 22, style: .continuous)
    }
}

// A thick-outline sticker badge with a solid "thickness" layer underneath.
struct GameStatBadge: View {
    let title: LocalizedStringKey
    let value: String
    let systemImage: String
    let tint: Color
    var progress: Double? = nil
    let reduceMotion: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(tint))

                Text(value)
                    .font(.system(.headline, design: .rounded, weight: .heavy).monospacedDigit())
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .contentTransition(.numericText())
                    .animation(motion, value: value)
            }

            Text(title)
                .font(.system(.caption2, design: .rounded, weight: .semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            if let progress {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(tint.opacity(0.16))
                        Capsule()
                            .fill(tint)
                            .frame(width: max(4, proxy.size.width * min(max(progress, 0), 1)))
                    }
                }
                .frame(height: 6)
                .animation(motion, value: progress)
            } else {
                HStack(spacing: 4) {
                    ForEach(0..<3, id: \.self) { index in
                        Capsule()
                            .fill(tint.opacity(index == 2 ? 0.18 : 0.55))
                            .frame(width: 12, height: 6)
                    }
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, minHeight: 76, alignment: .leading)
        .background {
            ZStack {
                StickerShape()
                    .fill(tint.opacity(0.65))
                    .offset(y: 4)
                StickerShape()
                    .fill(Color(uiColor: .secondarySystemBackground))
                    .overlay { StickerShape().fill(tint.opacity(0.14)) }
                    .overlay { StickerShape().stroke(tint, lineWidth: 2.5) }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(title))
        .accessibilityValue(Text(verbatim: value))
    }

    private var motion: Animation? {
        reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.65)
    }
}

// A two-layer candy button: the solid lower layer compresses when pressed.
struct CandyButtonStyle: ButtonStyle {
    let tint: Color
    let reduceMotion: Bool

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed

        return configuration.label
            .scaleEffect(pressed && !reduceMotion ? 0.96 : 1)
            .offset(y: pressed ? 3 : 0)
            .background {
                ZStack {
                    CandyShape()
                        .fill(tint.opacity(0.65))
                        .offset(y: pressed ? 1 : 5)
                    CandyShape()
                        .fill(Color(uiColor: .secondarySystemBackground))
                        .overlay { CandyShape().fill(tint.opacity(0.18)) }
                        .overlay { CandyShape().stroke(tint, lineWidth: 2.5) }
                }
            }
            .animation(motion, value: pressed)
    }

    private var motion: Animation? {
        reduceMotion ? nil : .spring(response: 0.18, dampingFraction: 0.7)
    }
}

struct GameActionButton: View {
    @Environment(\.isEnabled) private var isEnabled

    let title: LocalizedStringKey
    let systemImage: String
    let tint: Color
    let reduceMotion: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: systemImage)
                    .font(.system(size: 19, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(tint))

                Text(title)
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .frame(maxWidth: .infinity, minHeight: 72)
            .contentShape(CandyShape())
            .opacity(isEnabled ? 1 : 0.5)
        }
        .buttonStyle(CandyButtonStyle(tint: tint, reduceMotion: reduceMotion))
        .accessibilityLabel(Text(title))
    }
}
