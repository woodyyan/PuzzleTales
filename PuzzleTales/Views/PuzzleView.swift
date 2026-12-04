import SwiftUI
import UIKit

struct PuzzleView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @StateObject private var viewModel: PuzzleViewModel

    @State private var isSavingPhoto = false
    @State private var didSavePhoto = false
    @State private var saveToastID = 0
    @State private var photoSaveError: PhotoSaveError?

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
                        PuzzleControls(viewModel: viewModel, settingsStore: settingsStore)
                    }
                }
                .padding(24)
            } else {
                VStack(spacing: 12) {
                    PuzzleHUD(viewModel: viewModel)
                    boardArea()
                    PuzzleControls(viewModel: viewModel, settingsStore: settingsStore)
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)
                .padding(.bottom, 12)
            }
        }
        .navigationTitle(LocalizedStringKey(viewModel.isReviewingCompletion ? "Puzzle Complete" : "Puzzle"))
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
                    stars: viewModel.displayStars,
                    time: viewModel.formattedTime,
                    moves: viewModel.moveCount,
                    bestCombo: viewModel.bestCombo,
                    isNewComboRecord: viewModel.isNewComboRecord,
                    isCelebrating: !viewModel.reduceMotionEnabled,
                    isExpanded: viewModel.isCompletionPresented,
                    hasNextLevel: hasNextLevel,
                    isReviewMode: viewModel.isReviewingCompletion,
                    showsRunStats: viewModel.showsRunStats,
                    isSavingPhoto: isSavingPhoto,
                    onExpand: viewModel.showCompletionPanel,
                    onCollapse: viewModel.hideCompletionPanel,
                    onNextLevel: onNextLevel,
                    onReplay: viewModel.restart,
                    onSave: savePhoto,
                    onClose: { dismiss() }
                )
            }
        }
        .overlay(alignment: .top) {
            if didSavePhoto {
                SaveToast()
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .alert("Couldn't Save Image", isPresented: isShowingSaveError) {
            if photoSaveError?.needsSettings == true {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        openURL(url)
                    }
                }
            }
            Button("OK", role: .cancel) {}
        } message: {
            Text(photoSaveError?.errorDescription ?? "")
        }
        .animation(.spring(response: 0.36, dampingFraction: 0.86), value: viewModel.isCompleted)
        .animation(.spring(response: 0.32, dampingFraction: 0.86), value: didSavePhoto)
    }

    private var isShowingSaveError: Binding<Bool> {
        Binding(
            get: { photoSaveError != nil },
            set: { if !$0 { photoSaveError = nil } }
        )
    }

    /// Saves the full-resolution finished artwork, not a screenshot of the board.
    private func savePhoto() {
        guard !isSavingPhoto else { return }
        guard let image = viewModel.image else {
            photoSaveError = .missingImage
            return
        }

        isSavingPhoto = true
        didSavePhoto = false
        saveToastID += 1
        let toastID = saveToastID

        Task { @MainActor in
            do {
                try await PhotoLibrarySaver.save(image)
                isSavingPhoto = false
                didSavePhoto = true
                try? await Task.sleep(nanoseconds: 2_400_000_000)
                if saveToastID == toastID { didSavePhoto = false }
            } catch {
                isSavingPhoto = false
                photoSaveError = error as? PhotoSaveError
                    ?? PhotoSaveError.writeFailed(error.localizedDescription)
            }
        }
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

    private var progress: Double {
        guard viewModel.pieceCount > 0 else { return 0 }
        return Double(viewModel.placedCount) / Double(viewModel.pieceCount)
    }

    var body: some View {
        HStack(spacing: 10) {
            GameStatBadge(
                title: "Pieces",
                value: "\(viewModel.placedCount)/\(viewModel.pieceCount)",
                systemImage: "puzzlepiece.extension",
                tint: GameTint.blue.accent,
                progress: progress,
                reduceMotion: viewModel.reduceMotionEnabled
            )
            GameStatBadge(
                title: "Moves",
                value: viewModel.showsRunStats ? "\(viewModel.moveCount)" : "—",
                systemImage: "figure.walk",
                tint: GameTint.amber.accent,
                reduceMotion: viewModel.reduceMotionEnabled
            )
            GameStatBadge(
                title: "Time",
                value: viewModel.showsRunStats ? viewModel.formattedTime : "—",
                systemImage: "timer",
                tint: GameTint.teal.accent,
                reduceMotion: viewModel.reduceMotionEnabled
            )
        }
        .padding(.bottom, 4)
    }
}

private struct PuzzleControls: View {
    @ObservedObject var viewModel: PuzzleViewModel
    let settingsStore: SettingsStore

    private static let haptics = HapticsService()

    var body: some View {
        HStack(spacing: 10) {
            GameActionButton(
                title: "Preview",
                systemImage: "eye.fill",
                tint: GameTint.blue.accent,
                reduceMotion: viewModel.reduceMotionEnabled
            ) {
                tap()
                viewModel.isPreviewPresented = true
            }

            GameActionButton(
                title: "Hint",
                systemImage: "lightbulb.fill",
                tint: GameTint.amber.accent,
                reduceMotion: viewModel.reduceMotionEnabled
            ) {
                tap()
                viewModel.showHint()
            }

            GameActionButton(
                title: "Shuffle",
                systemImage: "shuffle",
                tint: GameTint.pink.accent,
                reduceMotion: viewModel.reduceMotionEnabled
            ) {
                tap()
                viewModel.restart()
            }
        }
        .padding(.top, 4)
        // After completion the floating bar takes this spot.
        .opacity(viewModel.isCompleted ? 0 : 1)
        .disabled(viewModel.isCompleted)
    }

    private func tap() {
        Self.haptics.playPickup(enabled: settingsStore.hapticsEnabled)
        if settingsStore.soundEnabled {
            SoundService.shared.playPickup()
        }
    }
}

private struct SaveToast: View {
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(Color.green)
            Text("Saved to Photos")
                .font(.subheadline.weight(.semibold))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.regularMaterial, in: Capsule())
        .shadow(color: .black.opacity(0.16), radius: 12, x: 0, y: 4)
        .accessibilityElement(children: .combine)
    }
}
