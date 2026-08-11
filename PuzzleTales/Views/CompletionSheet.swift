import SwiftUI

struct CompletionSheet: View {
    let level: PuzzleLevel
    let stars: Int
    let time: String
    let moves: Int
    let hasNextLevel: Bool
    let onNextLevel: () -> Void
    let onReplay: () -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 18) {
            Text("Puzzle Complete")
                .font(.title2.weight(.bold))

            HStack(spacing: 8) {
                ForEach(0..<3, id: \.self) { index in
                    Image(systemName: index < stars ? "star.fill" : "star")
                        .font(.largeTitle)
                        .foregroundStyle(index < stars ? .yellow : .secondary)
                }
            }

            Text(level.caption)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)

            HStack(spacing: 12) {
                CompletionStat(title: "Time", value: time)
                CompletionStat(title: "Moves", value: "\(moves)")
            }

            VStack(spacing: 10) {
                if hasNextLevel {
                    Button("Next Puzzle", action: onNextLevel)
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                }

                HStack {
                    Button("Play Again", action: onReplay)
                    Button("Story Map", action: onClose)
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(.top, 28)
        .padding(.horizontal, 20)
    }
}

private struct CompletionStat: View {
    let title: String
    let value: String

    var body: some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.headline.monospacedDigit())
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(Color(uiColor: .secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
