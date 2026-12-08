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
    let bestCombo: Int
    let isNewComboRecord: Bool
    let isCelebrating: Bool
    let isExpanded: Bool
    let hasNextLevel: Bool
    let canReadCompleteStory: Bool
    let onReadStory: () -> Void
    /// Finished level reopened for viewing: no confetti, no auto-expanded panel.
    let isReviewMode: Bool
    let showsRunStats: Bool
    let isSavingPhoto: Bool
    let onExpand: () -> Void
    let onCollapse: () -> Void
    let onNextLevel: () -> Void
    let onReplay: () -> Void
    let onSave: () -> Void
    let onClose: () -> Void

    var body: some View {
        ZStack(alignment: .bottom) {
            if isCelebrating && !isReviewMode {
                ConfettiLayer()
                    .allowsHitTesting(false)
                    .ignoresSafeArea()
                    .transition(.opacity)
            }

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
                    bestCombo: bestCombo,
                    isNewComboRecord: isNewComboRecord,
                    hasNextLevel: hasNextLevel,
                    canReadCompleteStory: canReadCompleteStory,
                    onReadStory: onReadStory,
                    showsRunStats: showsRunStats,
                    isSavingPhoto: isSavingPhoto,
                    onCollapse: onCollapse,
                    onNextLevel: onNextLevel,
                    onReplay: onReplay,
                    onSave: onSave,
                    onClose: onClose
                )
                .transition(.move(edge: .bottom).combined(with: .opacity))
            } else {
                CollapsedBar(
                    hasNextLevel: hasNextLevel,
                    canReadCompleteStory: canReadCompleteStory,
                    onReadStory: onReadStory,
                    isSavingPhoto: isSavingPhoto,
                    onExpand: onExpand,
                    onNextLevel: onNextLevel,
                    onReplay: onReplay,
                    onSave: onSave,
                    onClose: onClose
                )
                .padding(.bottom, 12)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .reservedRegionSafeArea()
    }
}

private struct CompletionPanel: View {
    let level: PuzzleLevel
    let pageNumber: Int
    let pageCount: Int
    let stars: Int
    let time: String
    let moves: Int
    let bestCombo: Int
    let isNewComboRecord: Bool
    let hasNextLevel: Bool
    let canReadCompleteStory: Bool
    let onReadStory: () -> Void
    let showsRunStats: Bool
    let isSavingPhoto: Bool
    let onCollapse: () -> Void
    let onNextLevel: () -> Void
    let onReplay: () -> Void
    let onSave: () -> Void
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
                .fill(Color.appCard)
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

            if showsRunStats {
                HStack(spacing: 6) {
                    Text(verbatim: time)
                    Text(verbatim: "·")
                    Text("\(moves) moves")
                }
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
            }

            if bestCombo >= 2 {
                HStack(spacing: 6) {
                    Text("Best combo ×\(bestCombo)")
                        .font(.subheadline.weight(.semibold))
                    if isNewComboRecord {
                        Text("New record")
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Color.accentColor.opacity(0.16)))
                            .foregroundStyle(Color.accentColor)
                    }
                }
                .padding(.top, showsRunStats ? -6 : 0)
            }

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

                if canReadCompleteStory {
                    readStoryButton("Read the Full Story")
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                } else {
                    readStoryButton("Read Story")
                        .buttonStyle(.bordered)
                        .controlSize(.large)
                }

                Button(action: onSave) {
                    Label(
                        isSavingPhoto ? LocalizedStringKey("Saving…") : LocalizedStringKey("Save to Photos"),
                        systemImage: "square.and.arrow.down"
                    )
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .disabled(isSavingPhoto)

                HStack(spacing: 10) {
                    Button(action: onReplay) {
                        Text("Replay").frame(maxWidth: .infinity)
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

    private func readStoryButton(_ title: LocalizedStringKey) -> some View {
        Button(action: onReadStory) {
            Label(title, systemImage: "book")
                .frame(maxWidth: .infinity)
        }
        .accessibilityIdentifier("puzzle.read-story")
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
    let canReadCompleteStory: Bool
    let onReadStory: () -> Void
    let isSavingPhoto: Bool
    let onExpand: () -> Void
    let onNextLevel: () -> Void
    let onReplay: () -> Void
    let onSave: () -> Void
    let onClose: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            Button(action: onExpand) {
                Label("Story", systemImage: "chevron.up")
                    .labelStyle(.iconOnly)
            }
            .buttonStyle(.bordered)
            .accessibilityLabel(Text("Story"))
            .accessibilityHint("Shows the story and results again")

            Button(action: onSave) {
                if isSavingPhoto {
                    ProgressView()
                        .controlSize(.small)
                        .frame(width: 22, height: 22)
                } else {
                    Label("Save to Photos", systemImage: "square.and.arrow.down")
                        .labelStyle(.iconOnly)
                }
            }
            .buttonStyle(.bordered)
            .disabled(isSavingPhoto)
            .accessibilityLabel(Text("Save to Photos"))

            Button(action: onReplay) {
                Label("Replay", systemImage: "arrow.counterclockwise")
            }
            .buttonStyle(.bordered)
            .accessibilityLabel(Text("Replay"))

            if hasNextLevel {
                Button(action: onNextLevel) {
                    Label("Next Puzzle", systemImage: "arrow.right")
                        .labelStyle(TrailingIconLabelStyle())
                }
                .buttonStyle(.borderedProminent)
            } else if canReadCompleteStory {
                Button(action: onReadStory) {
                    Label("Read the Full Story", systemImage: "book")
                        .labelStyle(.iconOnly)
                }
                .buttonStyle(.borderedProminent)
                .accessibilityLabel("Read the Full Story")
                .accessibilityIdentifier("puzzle.read-full-story")
            } else {
                Button(action: onClose) {
                    Text("Story Map")
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .controlSize(.regular)
        .padding(8)
        .background(.regularMaterial, in: Capsule())
        .shadow(color: .black.opacity(0.18), radius: 14, x: 0, y: 6)
    }
}

/// Falling confetti for the completion celebration.
private struct ConfettiLayer: View {
    private struct Flake: Identifiable {
        let id: Int
        let x: CGFloat
        let delay: Double
        let duration: Double
        let drift: CGFloat
        let size: CGFloat
        let color: Color
        let spin: Double
    }

    @State private var isFalling = false

    private static let colors: [Color] = [
        Color(red: 240 / 255, green: 178 / 255, blue: 74 / 255),
        Color(red: 231 / 255, green: 106 / 255, blue: 58 / 255),
        Color(red: 63 / 255, green: 174 / 255, blue: 138 / 255),
        Color(red: 120 / 255, green: 160 / 255, blue: 235 / 255)
    ]

    private var flakes: [Flake] {
        (0..<36).map { index in
            let jitter = Double(index) * 0.137
            return Flake(
                id: index,
                x: CGFloat((jitter.truncatingRemainder(dividingBy: 1))),
                delay: jitter.truncatingRemainder(dividingBy: 0.6),
                duration: 1.5 + (jitter * 1.7).truncatingRemainder(dividingBy: 0.9),
                drift: CGFloat(((index % 5) - 2)) * 14,
                size: CGFloat(6 + index % 4 * 2),
                color: Self.colors[index % Self.colors.count],
                spin: 360 * (index % 2 == 0 ? 1 : -1)
            )
        }
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .top) {
                ForEach(flakes) { flake in
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(flake.color)
                        .frame(width: flake.size, height: flake.size * 1.6)
                        .rotationEffect(.degrees(isFalling ? flake.spin : 0))
                        .position(
                            x: proxy.size.width * flake.x + (isFalling ? flake.drift : 0),
                            y: isFalling ? proxy.size.height + 40 : -40
                        )
                        .opacity(isFalling ? 0 : 1)
                        .animation(
                            .easeIn(duration: flake.duration).delay(flake.delay),
                            value: isFalling
                        )
                }
            }
            .onAppear { isFalling = true }
        }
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
