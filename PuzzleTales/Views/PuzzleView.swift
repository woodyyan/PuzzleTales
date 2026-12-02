import SwiftUI

struct PuzzleView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var viewModel: PuzzleViewModel

    let story: Story
    let level: PuzzleLevel
    let imageStore: StoryImageStore
    let progressStore: ProgressStore
    let settingsStore: SettingsStore
    let hasNextLevel: Bool
    let onNextLevel: () -> Void

    init(
        story: Story,
        level: PuzzleLevel,
        imageStore: StoryImageStore,
        progressStore: ProgressStore,
        settingsStore: SettingsStore,
        hasNextLevel: Bool,
        onNextLevel: @escaping () -> Void
    ) {
        self.story = story
        self.level = level
        self.imageStore = imageStore
        self.progressStore = progressStore
        self.settingsStore = settingsStore
        self.hasNextLevel = hasNextLevel
        self.onNextLevel = onNextLevel
        _viewModel = StateObject(
            wrappedValue: PuzzleViewModel(
                story: story,
                level: level,
                imageStore: imageStore,
                progressStore: progressStore,
                hapticsEnabled: { settingsStore.hapticsEnabled },
                soundEnabled: { settingsStore.soundEnabled },
                reduceMotion: { settingsStore.reduceMotion }
            )
        )
    }

    var body: some View {
        GeometryReader { proxy in
            if proxy.size.width >= 840 {
                HStack(spacing: 24) {
                    StoryContextPanel(story: story, level: level, image: viewModel.image)
                        .frame(width: min(340, proxy.size.width * 0.32))
                    VStack(spacing: 14) {
                        PuzzleHUD(viewModel: viewModel)
                        boardArea()
                        PuzzleControls(viewModel: viewModel)
                    }
                }
                .padding(24)
            } else {
                VStack(spacing: 12) {
                    PuzzleHUD(viewModel: viewModel)
                    boardArea()
                    PuzzleControls(viewModel: viewModel)
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)
                .padding(.bottom, 12)
            }
        }
        .navigationTitle("Puzzle")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $viewModel.isPreviewPresented) {
            PreviewSheet(image: viewModel.image, caption: level.caption)
        }
        .overlay {
            if viewModel.isCompleted {
                CompletionOverlay(
                    level: level,
                    pageNumber: (story.pages.firstIndex(of: level) ?? 0) + 1,
                    pageCount: story.pages.count,
                    stars: viewModel.completionStars,
                    time: viewModel.formattedTime,
                    moves: viewModel.moveCount,
                    bestCombo: viewModel.bestCombo,
                    isNewComboRecord: viewModel.isNewComboRecord,
                    isCelebrating: !viewModel.reduceMotionEnabled,
                    isExpanded: viewModel.isCompletionPresented,
                    hasNextLevel: hasNextLevel,
                    onExpand: viewModel.showCompletionPanel,
                    onCollapse: viewModel.hideCompletionPanel,
                    onNextLevel: onNextLevel,
                    onReplay: viewModel.restart,
                    onClose: { dismiss() }
                )
            }
        }
        .animation(.spring(response: 0.36, dampingFraction: 0.86), value: viewModel.isCompleted)
    }

    private func boardArea() -> some View {
        GeometryReader { proxy in
            ZStack {
                Color.clear
                    .onAppear {
                        viewModel.configureBoard(availableSize: proxy.size)
                    }
                    .onChange(of: proxy.size) { _, newSize in
                        viewModel.configureBoard(availableSize: newSize)
                    }

                PuzzleBoardView(viewModel: viewModel)
                    .frame(width: viewModel.boardSize.width, height: viewModel.boardSize.height)
                    .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
    }
}

private struct StoryContextPanel: View {
    let story: Story
    let level: PuzzleLevel
    let image: UIImage?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            }

            VStack(alignment: .leading, spacing: 8) {
                Text(story.title)
                    .font(.title2.weight(.semibold))
                Text(level.caption)
                    .font(.body)
                    .foregroundStyle(.secondary)
            }

            Spacer()
        }
        .padding(20)
        .background(Color(uiColor: .secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
    }
}

private struct PuzzleHUD: View {
    @ObservedObject var viewModel: PuzzleViewModel

    var body: some View {
        HStack(spacing: 10) {
            HUDItem(title: "Pieces", value: "\(viewModel.placedCount)/\(viewModel.pieceCount)")
            HUDItem(title: "Moves", value: "\(viewModel.moveCount)")
            HUDItem(title: "Time", value: viewModel.formattedTime)
        }
    }
}

private struct HUDItem: View {
    let title: LocalizedStringKey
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
        .padding(.vertical, 8)
        .background(Color(uiColor: .secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

private struct PuzzleControls: View {
    @ObservedObject var viewModel: PuzzleViewModel

    var body: some View {
        HStack(spacing: 10) {
            Button {
                viewModel.isPreviewPresented = true
            } label: {
                Label("Preview", systemImage: "eye")
            }

            Button {
                viewModel.showHint()
            } label: {
                Label("Hint", systemImage: "lightbulb")
            }

            Button(role: .destructive) {
                viewModel.restart()
            } label: {
                Label("Shuffle", systemImage: "shuffle")
            }
        }
        .buttonStyle(.bordered)
        .controlSize(.large)
        // After completion the floating bar takes this spot.
        .opacity(viewModel.isCompleted ? 0 : 1)
        .disabled(viewModel.isCompleted)
    }
}