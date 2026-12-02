import SwiftUI

/// Story-first completion panel. Collapses to a floating bar so the finished
/// picture can be admired, and can be reopened at any time.
struct CompletionOverlay: View {
    let level: PuzzleLevel
    let pageNumber: Int
    let pageCount: Int
    let stars: Int
    let time: String
    let moves: Int
    let isExpanded: Bool
    let hasNextLevel: Bool
    let onExpand: () -> Void
    let onCollapse: () -> Void
    let onNextLevel: () -> Void
    let onReplay: () -> Void
    let onClose: () -> Void

    var body: some View {
        ZStack(alignment: .bottom) {
            if isExpanded {
                LinearGradient(
                    colors: [.black.opacity(0), .black.opacity(0.45)],
                    startPoint: .center,
                    endPoint: .bottom
                )
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture(perform: onCollapse)
                .transition(.opacity)

                CompletionPanel(
                    level: level,
                    pageNumber: pageNumber,
                    pageCount: pageCount,
                    stars: stars,
                    time: time,
                    moves: moves,
                    hasNextLevel: hasNextLevel,
                    onCollapse: onCollapse,
                    onNextLevel: onNextLevel,
                    onReplay: onReplay,
                    onClose: onClose
                )
                .transition(.move(edge: .bottom).combined(with: .opacity))
            } else {
                CollapsedBar(
                    hasNextLevel: hasNextLevel,
                    onExpand: onExpand,
                    onNextLevel: onNextLevel,
                    onClose: onClose
                )
                .padding(.bottom, 12)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
    }
}

private struct CompletionPanel: View {
    let level: PuzzleLevel
    let pageNumber: Int
    let pageCount: Int
    let stars: Int
    let time: String
    let moves: Int
    let hasNextLevel: Bool
    let onCollapse: () -> Void
    let onNextLevel: () -> Void
    let onReplay: () -> Void
    let onClose: () -> Void

    @State private var dragOffset: CGFloat = 0

    var body: some View {
        ViewThatFits(in: .vertical) {
            content
            ScrollView { content }
                .scrollBounceBehavior(.basedOnSize)
        }
        .frame(maxWidth: 520)
        .background(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(Color(uiColor: .systemBackground))
                .shadow(color: .black.opacity(0.25), radius: 24, x: 0, y: -6)
                .ignoresSafeArea(edges: .bottom)
        )
        .padding(.horizontal, 8)
        .offset(y: max(0, dragOffset))
        .gesture(
            DragGesture()
                .onChanged { dragOffset = $0.translation.height }
                .onEnded { value in
                    if value.translation.height > 80 || value.predictedEndTranslation.height > 160 {
                        onCollapse()
                    }
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { dragOffset = 0 }
                }
        )
    }

    private var content: some View {
        VStack(spacing: 16) {
            Button(action: onCollapse) {
                Label("Hide to view picture", systemImage: "chevron.down")
                    .font(.footnote.weight(.semibold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(Color(uiColor: .secondarySystemBackground)))
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .padding(.top, 10)

            HStack(spacing: 6) {
                ForEach(0..<3, id: \.self) { index in
                    Image(systemName: index < stars ? "star.fill" : "star")
                        .font(.title)
                        .foregroundStyle(index < stars ? Color.yellow : Color.secondary.opacity(0.4))
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(stars) of 3 stars")

            StoryCaptionCard(caption: level.caption, pageNumber: pageNumber, pageCount: pageCount)

            HStack(spacing: 6) {
                Text(verbatim: time)
                Text(verbatim: "·")
                Text("\(moves) moves")
            }
            .font(.subheadline.monospacedDigit())
            .foregroundStyle(.secondary)

            VStack(spacing: 10) {
                if hasNextLevel {
                    Button(action: onNextLevel) {
                        Label("Next Puzzle", systemImage: "arrow.right")
                            .labelStyle(TrailingIconLabelStyle())
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                }

                HStack(spacing: 10) {
                    Button(action: onReplay) {
                        Text("Play Again").frame(maxWidth: .infinity)
                    }
                    Button(action: onClose) {
                        Text("Story Map").frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 20)
    }
}

/// The one-line story beat, presented as the hero of the panel.
private struct StoryCaptionCard: View {
    let caption: String
    let pageNumber: Int
    let pageCount: Int

    var body: some View {
        VStack(spacing: 10) {
            Text("PAGE \(pageNumber) OF \(pageCount)")
                .font(.caption.weight(.bold))
                .tracking(1.2)
                .foregroundStyle(Color.accentColor)

            Text(verbatim: "\u{201C}\(caption)\u{201D}")
                .font(.system(.title2, design: .serif).weight(.semibold))
                .foregroundStyle(.primary)
                .multilineTextAlignment(.center)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
                .minimumScaleFactor(0.85)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
        .padding(.horizontal, 18)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color.accentColor.opacity(0.10))
        )
        .accessibilityElement(children: .combine)
    }
}

private struct CollapsedBar: View {
    let hasNextLevel: Bool
    let onExpand: () -> Void
    let onNextLevel: () -> Void
    let onClose: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Button(action: onExpand) {
                Label("Story", systemImage: "chevron.up")
                    .padding(.horizontal, 6)
            }
            .buttonStyle(.bordered)
            .accessibilityHint("Shows the story and results again")

            if hasNextLevel {
                Button(action: onNextLevel) {
                    Label("Next Puzzle", systemImage: "arrow.right")
                        .labelStyle(TrailingIconLabelStyle())
                        .padding(.horizontal, 6)
                }
                .buttonStyle(.borderedProminent)
            } else {
                Button(action: onClose) {
                    Text("Story Map").padding(.horizontal, 6)
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .controlSize(.large)
        .padding(8)
        .background(.regularMaterial, in: Capsule())
        .shadow(color: .black.opacity(0.18), radius: 14, x: 0, y: 6)
    }
}

private struct TrailingIconLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.title
            configuration.icon
        }
    }
}