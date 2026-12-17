import Foundation
import Combine

@MainActor
final class LibraryViewModel: ObservableObject {
    @Published private(set) var stories: [Story] = []
    /// Session-scoped order. Progress changes refresh card counts but never this snapshot.
    @Published private(set) var sections: [StorySection] = []
    @Published private(set) var sortMode: LibrarySortMode = .default
    @Published private(set) var loadError: String?

    private let repository: StoryRepository
    private let progressStore: ProgressStore
    private var storyByID: [String: Story] = [:]

    init(progressStore: ProgressStore, repository: StoryRepository? = nil) {
        // Resolve the default inside the actor-isolated initializer.
        self.repository = repository ?? StoryRepository()
        self.progressStore = progressStore
    }

    /// Convenience inits for callers that have no progress to display.
    convenience init() {
        self.init(progressStore: ProgressStore(defaults: nil))
    }

    convenience init(repository: StoryRepository) {
        self.init(progressStore: ProgressStore(defaults: nil), repository: repository)
    }

    func load() {
        do {
            let loaded = try repository.loadStories()
            stories = loaded
            storyByID = Dictionary(uniqueKeysWithValues: loaded.map { ($0.id, $0) })
            loadError = nil
            recompute()
        } catch {
            stories = []
            storyByID = [:]
            sections = []
            loadError = error.localizedDescription
        }
    }

    func story(withID id: String) -> Story? {
        storyByID[id]
    }

    /// A user-initiated sort change: safe to animate because the user expects it.
    func apply(sort mode: LibrarySortMode) {
        guard mode != sortMode else { return }
        sortMode = mode
        recompute()
    }

    /// Cold start, returning from background, or an explicit user action only.
    /// Never call this from `onAppear` of the library: finishing the last puzzle
    /// must not make the card jump out from under the player.
    func recompute() {
        guard !stories.isEmpty else {
            sections = []
            return
        }
        sections = computeSections()
    }

    private func computeSections() -> [StorySection] {
        switch sortMode {
        case .catalog:
            return [StorySection(kind: .catalog, storyIDs: stories.map(\.id))]
        case .title:
            let ids = stories.map(\.id).sorted {
                (storyByID[$0]?.title ?? "").localizedStandardCompare(storyByID[$1]?.title ?? "") == .orderedAscending
            }
            return [StorySection(kind: .title, storyIDs: ids)]
        case .default:
            var groups: [StorySectionKind: [String]] = [:]
            for story in stories {
                groups[sectionKind(for: story), default: []].append(story.id)
            }
            // Group iteration follows catalog order, so each section is stable.
            return [StorySectionKind.ongoing, .notStarted, .completed].compactMap { kind in
                guard let ids = groups[kind], !ids.isEmpty else { return nil }
                return StorySection(kind: kind, storyIDs: ids)
            }
        }
    }

    private func sectionKind(for story: Story) -> StorySectionKind {
        let completed = progressStore.completedCount(in: story)
        if completed == story.pages.count { return .completed }
        let hasResumableBoard = story.pages.contains {
            progressStore.activePuzzle(for: $0.id)?.isPlayable == true
        }
        if completed > 0 || hasResumableBoard { return .ongoing }
        return .notStarted
    }
}
