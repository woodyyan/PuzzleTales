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
    }

    private func advanceToNextLevel() {
        guard currentIndex + 1 < story.pages.count else { return }
        currentIndex += 1
    }
}
