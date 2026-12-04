import SwiftUI

struct StoryPuzzleFlowView: View {
    @EnvironmentObject private var progressStore: ProgressStore
    @EnvironmentObject private var settingsStore: SettingsStore

    let story: Story
    let startIndex: Int
    let imageStore: StoryImageStore

    @State private var currentIndex: Int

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
            onNextLevel: advanceToNextLevel
        )
        .id(story.pages[currentIndex].id)
        // Owned by the flow, not the level: changing levels rebuilds PuzzleView
        // via .id, but the melody must keep looping without a restart.
        .onAppear(perform: updateBackgroundMusic)
        .onDisappear {
            SoundService.shared.stopBackgroundMusic()
        }
        .onChange(of: settingsStore.musicEnabled) { _, _ in
            updateBackgroundMusic()
        }
    }

    private func updateBackgroundMusic() {
        if settingsStore.musicEnabled {
            SoundService.shared.startBackgroundMusic()
        } else {
            SoundService.shared.stopBackgroundMusic()
        }
    }

    private func advanceToNextLevel() {
        guard currentIndex + 1 < story.pages.count else { return }
        currentIndex += 1
    }
}
