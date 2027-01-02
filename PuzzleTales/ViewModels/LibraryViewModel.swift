import Foundation
import Combine

@MainActor
final class LibraryViewModel: ObservableObject {
    @Published private(set) var stories: [Story] = []
    @Published private(set) var bigPictures: [BigPicture] = []
    /// Session-scoped order. Progress changes refresh card counts but never this snapshot.
    @Published private(set) var sections: [StorySection] = []
    @Published private(set) var sortMode: LibrarySortMode = .default
    /// Players without the full catalog see the free stories first in
    /// each section, so the free offer is visible without scrolling.
    /// Set by the library view from the entitlement state.
    var prioritizesFreeStories = false {
        didSet {
            if prioritizesFreeStories != oldValue { recompute() }
        }
    }
    @Published private(set) var loadError: String?

    private let repository: StoryRepository
    private let progressStore: ProgressStore
    /// Nil loads the bundled catalog in `load()`; tests may inject pictures.
    private let injectedBigPictures: [BigPicture]?
    private var storyByID: [String: Story] = [:]
    private var bigPictureByID: [String: BigPicture] = [:]

    init(
        progressStore: ProgressStore,
        repository: StoryRepository? = nil,
        bigPictures: [BigPicture]? = nil
    ) {
        // Resolve the default inside the actor-isolated initializer.
        self.repository = repository ?? StoryRepository()
        self.progressStore = progressStore
        self.injectedBigPictures = bigPictures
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
            // A big-picture decode failure yields an empty list, never an
            // error screen: the story library must survive it.
            bigPictures = injectedBigPictures ?? BigPictureRepository.load()
            bigPictureByID = Dictionary(uniqueKeysWithValues: bigPictures.map { ($0.id, $0) })
            // Forget progress for stories removed from the catalog so
            // upgraders never see or carry stale entries.
            progressStore.pruneProgress(
                validLevelIDs: Set(loaded.flatMap { $0.pages.map(\.id) })
                    .union(bigPictures.flatMap { picture in
                        picture.cells.map { picture.levelID(forCell: $0.index) }
                    }),
                validBigPictureIDs: Set(bigPictures.map(\.id))
            )
            loadError = nil
            recompute()
        } catch {
            stories = []
            storyByID = [:]
            bigPictures = []
            bigPictureByID = [:]
            sections = []
            loadError = error.localizedDescription
        }
    }

    /// The catalog is append-ordered by release. Always feature the most
    /// recently added unfinished story, irrespective of the library sort.
    /// When all stories are collected, keep the latest cover for revisiting.
    /// Read live progress rather than the session-frozen section snapshot.
    var heroStory: Story? {
        stories.last(where: { sectionKind(for: $0) != .completed }) ?? stories.last
    }

    func story(withID id: String) -> Story? {
        storyByID[id]
    }

    func bigPicture(withID id: String) -> BigPicture? {
        bigPictureByID[id]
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
            return [StorySection(
                kind: .catalog,
                storyIDs: stories.map(\.id),
                bigPictureIDs: bigPictures.map(\.id)
            )]
        case .title:
            let ids = stories.map(\.id).sorted {
                (storyByID[$0]?.title ?? "").localizedStandardCompare(storyByID[$1]?.title ?? "") == .orderedAscending
            }
            // The view interleaves big pictures by title, like stories.
            return [StorySection(kind: .title, storyIDs: ids, bigPictureIDs: bigPictures.map(\.id))]
        case .default:
            var groups: [StorySectionKind: [String]] = [:]
            for story in stories {
                groups[sectionKind(for: story), default: []].append(story.id)
            }
            var pictureGroups: [StorySectionKind: [String]] = [:]
            for picture in bigPictures {
                pictureGroups[sectionKind(for: picture), default: []].append(picture.id)
            }
            // Group iteration follows catalog order, so each section is stable.
            return [StorySectionKind.ongoing, .notStarted, .completed].compactMap { kind in
                var ids = groups[kind] ?? []
                var pictureIDs = pictureGroups[kind] ?? []
                if prioritizesFreeStories {
                    ids = freeFirst(ids, freeIDs: EntitlementStore.freeStoryIDs)
                    pictureIDs = freeFirst(pictureIDs, freeIDs: EntitlementStore.freeBigPictureIDs)
                }
                guard !ids.isEmpty || !pictureIDs.isEmpty else { return nil }
                return StorySection(kind: kind, storyIDs: ids, bigPictureIDs: pictureIDs)
            }
        }
    }

    /// Stable partition: free items first, catalog order otherwise.
    private func freeFirst(_ ids: [String], freeIDs: Set<String>) -> [String] {
        ids.filter { freeIDs.contains($0) } + ids.filter { !freeIDs.contains($0) }
    }

    func sectionKind(for story: Story) -> StorySectionKind {
        let completed = progressStore.completedCount(in: story)
        if completed == story.pages.count { return .completed }
        let hasResumableBoard = story.pages.contains {
            progressStore.activePuzzle(for: $0.id)?.isPlayable == true
        }
        if completed > 0 || hasResumableBoard { return .ongoing }
        return .notStarted
    }

    /// Same rules as a story, counted in cells: 0 not started,
    /// 1–8 (or a resumable board) ongoing, 9/9 completed.
    private func sectionKind(for picture: BigPicture) -> StorySectionKind {
        let completed = progressStore.completedCells(for: picture).count
        if completed >= BigPicture.cellCount { return .completed }
        let hasResumableBoard = picture.cells.contains {
            progressStore.activePuzzle(for: picture.levelID(forCell: $0.index))?.isPlayable == true
        }
        if completed > 0 || hasResumableBoard { return .ongoing }
        return .notStarted
    }
}
