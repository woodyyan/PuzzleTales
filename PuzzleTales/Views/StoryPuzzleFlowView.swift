import SwiftUI

struct StoryPuzzleFlowView: View {
    @EnvironmentObject private var progressStore: ProgressStore
    @EnvironmentObject private var settingsStore: SettingsStore
    @Environment(\.dismiss) private var dismiss

    let story: Story
    let startIndex: Int
    let imageStore: StoryImageStore

    @State private var currentIndex: Int
    @State private var isReaderPresented = false
    @State private var readerExit: StoryReaderExit?
    /// Next level was entered through its predecessor's hotspot: let the new
    /// board open out of the dive's warm light.
    @State private var arrivalFromHotspot = false

    private var canReadCompleteStory: Bool {
        currentIndex == story.pages.count - 1 && progressStore.readingProgress(in: story).isComplete
    }

    init(story: Story, startIndex: Int, imageStore: StoryImageStore) {
        self.story = story
        self.startIndex = startIndex
        self.imageStore = imageStore
        _currentIndex = State(initialValue: startIndex)
    }

    var body: some View {
        PuzzleView(
            story: story,
            level: story.pages[currentIndex],
            imageStore: imageStore,
            progressStore: progressStore,
            settingsStore: settingsStore,
            hasNextLevel: currentIndex + 1 < story.pages.count,
            canReadCompleteStory: canReadCompleteStory,
            arrivalFromHotspot: arrivalFromHotspot,
            onNextLevel: advanceToNextLevel,
            onReadStory: { isReaderPresented = true }
        )
        .id(story.pages[currentIndex].id)
        // Keep the lock outside the level identity so advancing between
        // puzzles does not release and reacquire the navigation gestures.
        .puzzleBackSwipeDisabled()
        .fullScreenCover(isPresented: $isReaderPresented, onDismiss: handleReaderExit) {
            StoryReaderView(
                story: story,
                imageStore: imageStore,
                progressStore: progressStore,
                initialPageID: canReadCompleteStory ? nil : story.pages[currentIndex].id,
                onExit: { readerExit = $0 }
            )
        }
        // Owned by the flow, not the level: changing levels rebuilds PuzzleView
        // via .id, but the melody must keep looping without a restart.
        .onAppear(perform: updateBackgroundMusic)
        .onDisappear {
            SoundService.shared.stopBackgroundMusic()
        }
        .onChange(of: settingsStore.musicEnabled) { _, _ in
            updateBackgroundMusic()
        }
        // The score follows the three acts: entering a new scene may move
        // the stem mix (opening / rising / valley / climax / finale).
        .onChange(of: currentIndex) { _, index in
            SoundService.shared.setMusicScene(index: index, count: story.pages.count)
        }
    }

    private func updateBackgroundMusic() {
        if settingsStore.musicEnabled {
            SoundService.shared.setMusicScene(index: currentIndex, count: story.pages.count)
            SoundService.shared.startBackgroundMusic()
        } else {
            SoundService.shared.stopBackgroundMusic()
        }
    }

    private func handleReaderExit() {
        let destination = readerExit
        readerExit = nil
        switch destination {
        case .puzzle(let index):
            if progressStore.isUnlocked(levelIndex: index, in: story) {
                arrivalFromHotspot = false
                currentIndex = index
            }
        case .story:
            dismiss()
        case nil:
            break
        }
    }

    private func advanceToNextLevel() {
        guard currentIndex + 1 < story.pages.count else { return }
        arrivalFromHotspot = story.pages[currentIndex].hotspot != nil
        currentIndex += 1
    }
}
