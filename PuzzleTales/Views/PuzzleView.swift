import SwiftUI
import UIKit

struct PuzzleView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var viewModel: PuzzleViewModel

    @State private var boardFrame: CGRect = .zero
    @State private var isSavingPhoto = false
    @State private var didSavePhoto = false
    @State private var saveToastID = 0
    @State private var photoSaveError: PhotoSaveError?
    /// True while the post-hotspot arrival shot covers the freshly built board.
    @State private var showsArrival = false

    let story: Story
    let level: PuzzleLevel
    let imageStore: StoryImageStore
    let progressStore: ProgressStore
    let settingsStore: SettingsStore
    let hasNextLevel: Bool
    let canReadCompleteStory: Bool
    /// This level was reached by diving through the previous page's hotspot;
    /// open out of the warm light instead of cutting straight to the board.
    let arrivalFromHotspot: Bool
    let onNextLevel: () -> Void
    let onReadStory: () -> Void
    /// Set for big-picture cells: completion returns to the overview.
    var completionPrimaryTitle: LocalizedStringKey? = nil

    init(
        story: Story,
        level: PuzzleLevel,
        imageStore: StoryImageStore,
        progressStore: ProgressStore,
        settingsStore: SettingsStore,
        hasNextLevel: Bool,
        canReadCompleteStory: Bool,
        arrivalFromHotspot: Bool = false,
        onNextLevel: @escaping () -> Void,
        onReadStory: @escaping () -> Void,
        completionPrimaryTitle: LocalizedStringKey? = nil
    ) {
        self.arrivalFromHotspot = arrivalFromHotspot
        self.story = story
        self.level = level
        self.imageStore = imageStore
        self.progressStore = progressStore
        self.settingsStore = settingsStore
        self.hasNextLevel = hasNextLevel
        self.canReadCompleteStory = canReadCompleteStory
        self.onNextLevel = onNextLevel
        self.onReadStory = onReadStory
        self.completionPrimaryTitle = completionPrimaryTitle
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
                    VStack(spacing: 10) {
                        PuzzleHUD(viewModel: viewModel)
                        boardArea()
                        PuzzleControls(viewModel: viewModel, settingsStore: settingsStore)
                    }
                }
                .padding(24)
            } else {
                VStack(spacing: 8) {
                    PuzzleHUD(viewModel: viewModel)
                    boardArea()
                    PuzzleControls(viewModel: viewModel, settingsStore: settingsStore)
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)
                .padding(.bottom, 12)
            }
        }
        .reservedRegionSafeArea()
        // Dragging the leftmost column starts inside the system back-swipe
        // edge zone; deferring system gestures makes the first edge swipe
        // move the piece and only a second swipe go back.
        .defersSystemGestures(on: .horizontal)
        .appScreenBackground()
        .navigationTitle(LocalizedStringKey(viewModel.isReviewingCompletion ? "Puzzle Complete" : "Puzzle"))
        .navigationBarTitleDisplayMode(.inline)
        // The finished picture takes the whole screen; Story Map stays reachable from the menu.
        .toolbar(viewModel.isCompleted ? .hidden : .visible, for: .navigationBar)
        .onPreferenceChange(PuzzleBoardFrameKey.self) { frame in
            boardFrame = frame
        }
        .onAppear {
            if arrivalFromHotspot, !viewModel.reduceMotionEnabled, viewModel.image != nil {
                showsArrival = true
            }
        }
        // Cover the back button / tab switch, the app going to background, and
        // the OS terminating the app before a move-based save happens.
        .onDisappear { viewModel.saveProgress() }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase != .active { viewModel.saveProgress() }
        }
        .sheet(isPresented: $viewModel.isPreviewPresented) {
            PreviewSheet(image: viewModel.image, caption: level.caption)
        }
        .overlay {
            if viewModel.isCompleted {
                CompletionOverlay(
                    image: viewModel.image,
                    caption: level.caption,
                    hotspot: level.hotspot,
                    columns: viewModel.grid.columns,
                    rows: viewModel.grid.rows,
                    lastPoint: viewModel.mergeEvent.token > 0 ? viewModel.mergeEvent.point : nil,
                    boardFrame: boardFrame,
                    pageNumber: (story.pages.firstIndex(of: level) ?? 0) + 1,
                    pageCount: story.pages.count,
                    stars: viewModel.displayStars,
                    time: viewModel.formattedTime,
                    moves: viewModel.moveCount,
                    bestCombo: viewModel.bestCombo,
                    isNewComboRecord: viewModel.isNewComboRecord,
                    hasNextLevel: hasNextLevel,
                    canReadCompleteStory: canReadCompleteStory,
                    showsRunStats: viewModel.showsRunStats,
                    isSavingPhoto: isSavingPhoto,
                    isReviewMode: viewModel.isReviewingCompletion,
                    reduceMotion: viewModel.reduceMotionEnabled,
                    animationToken: viewModel.completionAnimationToken,
                    isChromeVisible: viewModel.isCompletionChromeVisible,
                    onReadStory: onReadStory,
                    onOpenDetails: viewModel.openCompletionDetails,
                    onNextLevel: onNextLevel,
                    onReplay: viewModel.restart,
                    onSave: savePhoto,
                    onClose: { dismiss() },
                    onSettled: viewModel.revealCompletionChrome,
                    primaryTitleOverride: completionPrimaryTitle,
                    storyTitle: story.title
                )
                // iPhone Duo fold / camera regions: keep the caption capsule and
                // action bar out of reserved regions.
                .reservedRegionSafeArea()
                .sheet(isPresented: isShowingDetails) {
                    CompletionDetailsSheet(
                        pageNumber: (story.pages.firstIndex(of: level) ?? 0) + 1,
                        pageCount: story.pages.count,
                        stars: viewModel.displayStars,
                        time: viewModel.formattedTime,
                        moves: viewModel.moveCount,
                        bestCombo: viewModel.bestCombo,
                        isNewComboRecord: viewModel.isNewComboRecord,
                        showsRunStats: viewModel.showsRunStats,
                        onClose: viewModel.closeCompletionDetails
                    )
                    .presentationDetents([.height(340)])
                    .presentationDragIndicator(.visible)
                    .presentationCornerRadius(28)
                }
            }
        }
        .overlay {
            if showsArrival, let image = viewModel.image {
                GeometryReader { proxy in
                    let localBoard = CGRect(
                        x: boardFrame.minX - proxy.frame(in: .global).minX,
                        y: boardFrame.minY - proxy.frame(in: .global).minY,
                        width: boardFrame.width,
                        height: boardFrame.height
                    )
                    HotspotArrivalView(
                        image: image,
                        boardRect: Self.fittedRect(in: localBoard, imageSize: image.size),
                        reduceMotion: viewModel.reduceMotionEnabled
                    ) {
                        showsArrival = false
                    }
                }
                .ignoresSafeArea()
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
        .animation(.spring(response: 0.32, dampingFraction: 0.86), value: didSavePhoto)
    }

    /// Where the board actually draws the artwork (aspect-fit inside the
    /// board area), in the arrival overlay's local coordinates.
    private static func fittedRect(in board: CGRect, imageSize: CGSize) -> CGRect {
        guard board.width > 0, board.height > 0, imageSize.width > 0, imageSize.height > 0 else {
            return .zero
        }
        let aspect = imageSize.height / imageSize.width
        let width = min(board.width, board.height / max(aspect, 0.01))
        let height = width * aspect
        return CGRect(
            x: board.minX + (board.width - width) / 2,
            y: board.minY + (board.height - height) / 2,
            width: width,
            height: height
        )
    }

    private var isShowingDetails: Binding<Bool> {
        Binding(
            get: { viewModel.isCompletionDetailsPresented },
            set: { if !$0 { viewModel.closeCompletionDetails() } }
        )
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
                    // These callbacks run inside a SwiftUI view update; deferring
                    // one turn keeps the viewModel's @Published writes out of it.
                    .onAppear {
                        let size = proxy.size
                        Task { @MainActor in
                            viewModel.configureBoard(availableSize: size)
                        }
                    }
                    .onChange(of: proxy.size) { _, newSize in
                        Task { @MainActor in
                            viewModel.configureBoard(availableSize: newSize)
                        }
                    }

                // Once solved, the completion stage draws the picture itself from
                // this exact frame, so the raw board is hidden to avoid double art.
                PuzzleBoardView(viewModel: viewModel)
                    .frame(width: viewModel.boardSize.width, height: viewModel.boardSize.height)
                    .opacity(viewModel.isCompleted ? 0 : 1)
                    .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
                    .background(
                        GeometryReader { boardProxy in
                            // Where the reveal grows from; followed live so rotation stays right.
                            Color.clear.preference(
                                key: PuzzleBoardFrameKey.self,
                                value: boardProxy.frame(in: .global)
                            )
                        }
                    )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
    }
}

/// Global frame of the puzzle board, read by the completion reveal.
private struct PuzzleBoardFrameKey: PreferenceKey {
    static var defaultValue: CGRect = .zero
    static func reduce(value: inout CGRect, nextValue: () -> CGRect) {
        let next = nextValue()
        if next.width > 0, next.height > 0 { value = next }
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
        .background(Color.appCard)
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
        VStack(spacing: 6) {
            HStack(spacing: 10) {
                GameStatBadge(
                    title: "Pieces",
                    value: "\(viewModel.placedCount)/\(viewModel.pieceCount)",
                    systemImage: "puzzlepiece.extension",
                    reduceMotion: viewModel.reduceMotionEnabled
                )
                .accessibilityIdentifier("puzzle.piece-count")
                GameStatBadge(
                    title: "Moves",
                    value: viewModel.showsRunStats ? "\(viewModel.moveCount)" : "—",
                    systemImage: "figure.walk",
                    reduceMotion: viewModel.reduceMotionEnabled
                )
                GameStatBadge(
                    title: "Time",
                    value: viewModel.showsRunStats ? viewModel.formattedTime : "—",
                    systemImage: "timer",
                    reduceMotion: viewModel.reduceMotionEnabled
                )
            }

            // A hairline instead of the old coloured progress bar.
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.07))
                    Capsule()
                        .fill(Color.primary.opacity(0.28))
                        .frame(width: max(2, proxy.size.width * min(max(progress, 0), 1)))
                }
            }
            .frame(height: 2)
            .animation(viewModel.reduceMotionEnabled ? nil : .easeOut(duration: 0.25), value: progress)
        }
        .frame(maxWidth: 460)
        .padding(.bottom, 2)
    }
}

private struct PuzzleControls: View {
    @ObservedObject var viewModel: PuzzleViewModel
    let settingsStore: SettingsStore
    @State private var isShuffleConfirmationPresented = false

    private static let haptics = HapticsService()

    var body: some View {
        HStack(spacing: 8) {
            GameActionButton(
                title: "Preview",
                systemImage: "eye",
                reduceMotion: viewModel.reduceMotionEnabled
            ) {
                tap()
                viewModel.isPreviewPresented = true
            }

            GameActionButton(
                title: "Hint",
                systemImage: "lightbulb",
                reduceMotion: viewModel.reduceMotionEnabled
            ) {
                tap()
                viewModel.showHint()
            }

            GameActionButton(
                title: "Shuffle",
                systemImage: "shuffle",
                reduceMotion: viewModel.reduceMotionEnabled
            ) {
                tap()
                // Shuffling discards the current board; confirm first
                // when there is progress to lose.
                if viewModel.moveCount > 0 {
                    isShuffleConfirmationPresented = true
                } else {
                    viewModel.restart()
                }
            }
        }
        .frame(maxWidth: 400)
        .padding(.top, 2)
        .confirmationDialog(
            "Shuffle the pieces?",
            isPresented: $isShuffleConfirmationPresented,
            titleVisibility: .visible
        ) {
            Button("Shuffle", role: .destructive) {
                viewModel.restart()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your current progress on this puzzle will be lost.")
        }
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
