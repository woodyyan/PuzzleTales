import Foundation
import Testing
@testable import PuzzleTales

@MainActor
struct LibrarySortOrderTests {
    private func makeLibrary() throws -> (LibraryViewModel, ProgressStore, [Story]) {
        let stories = try StoryRepository().loadStories()
        let progress = ProgressStore(defaults: nil)
        let viewModel = LibraryViewModel(progressStore: progress)
        viewModel.load()
        return (viewModel, progress, stories)
    }

    @Test func heroFollowsNewestUnfinishedStoryWithoutResortingLibrary() throws {
        let (viewModel, progress, stories) = try makeLibrary()
        let latest = try #require(stories.last)
        let previous = try #require(stories.dropLast().last)
        #expect(viewModel.heroStory?.id == latest.id)

        progress.saveActivePuzzle(unfinishedBoard(), for: latest.pages[0].id)
        #expect(viewModel.sectionKind(for: latest) == .ongoing)
        #expect(viewModel.heroStory?.id == latest.id)

        for page in latest.pages.dropLast() {
            progress.recordCompletion(levelID: page.id, stars: 1)
        }
        #expect(viewModel.heroStory?.id == latest.id)
        let frozenSections = viewModel.sections
        progress.recordCompletion(levelID: latest.pages.last!.id, stars: 1)
        #expect(viewModel.heroStory?.id == previous.id)
        #expect(viewModel.sections == frozenSections)

        viewModel.apply(sort: .title)
        #expect(viewModel.heroStory?.id == previous.id)
        viewModel.apply(sort: .catalog)
        #expect(viewModel.heroStory?.id == previous.id)

        for story in stories {
            for page in story.pages {
                progress.recordCompletion(levelID: page.id, stars: 1)
            }
        }
        #expect(viewModel.heroStory?.id == latest.id)
        #expect(viewModel.sectionKind(for: latest) == .completed)

        progress.resetAll()
        #expect(viewModel.heroStory?.id == latest.id)
        #expect(viewModel.sectionKind(for: latest) == .notStarted)
    }

    @Test func threeSectionsKeepCatalogOrderAndSkipEmptySections() throws {
        let (viewModel, progress, stories) = try makeLibrary()
        // No progress yet: one single section, no empty headers.
        #expect(viewModel.sections.map(\.kind) == [.notStarted])
        #expect(viewModel.sections[0].storyIDs.count == stories.count)

        for page in stories[3].pages.prefix(4) {
            progress.recordCompletion(levelID: page.id, stars: 1)
        }
        for page in stories[1].pages {
            progress.recordCompletion(levelID: page.id, stars: 1)
        }
        progress.saveActivePuzzle(unfinishedBoard(), for: stories[18].pages[0].id)
        viewModel.recompute()

        #expect(viewModel.sections.map(\.kind) == [.ongoing, .notStarted, .completed])
        #expect(viewModel.sections[0].storyIDs == [stories[3].id, stories[18].id])
        #expect(viewModel.sections[2].storyIDs == [stories[1].id])
        #expect(viewModel.sections.reduce(0) { $0 + $1.storyIDs.count } == stories.count)
    }

    @Test func finishingTheLastPuzzleDoesNotMoveTheCardUntilRecompute() throws {
        let (viewModel, progress, stories) = try makeLibrary()
        let story = stories[3]
        for page in story.pages.prefix(4) {
            progress.recordCompletion(levelID: page.id, stars: 1)
        }
        viewModel.recompute()
        let snapshot = viewModel.sections
        #expect(snapshot[0].storyIDs == [story.id])

        for page in story.pages.dropFirst(4) {
            progress.recordCompletion(levelID: page.id, stars: 1)
        }
        // Progress is live, but the order snapshot is frozen for this session.
        #expect(progress.completedCount(in: story) == story.pages.count)
        #expect(viewModel.sections == snapshot)

        viewModel.recompute()
        #expect(viewModel.sections.map(\.kind) == [.notStarted, .completed])
        #expect(viewModel.sections[1].storyIDs == [story.id])
    }

    @Test func bigPicturesSortIntoSameSectionsAsStories() throws {
        let (viewModel, progress, _) = try makeLibrary()
        let pictures = viewModel.bigPictures
        try #require(pictures.count >= 2)

        // Untouched big pictures start in Not Started, like stories.
        let notStarted = viewModel.sections.first { $0.kind == .notStarted }
        #expect(notStarted?.bigPictureIDs == pictures.map(\.id))

        for cell in 0..<5 {
            progress.markCellCompleted(cell, for: pictures[0])
        }
        for cell in 0..<BigPicture.cellCount {
            progress.markCellCompleted(cell, for: pictures[1])
        }
        viewModel.recompute()

        #expect(viewModel.sections.first { $0.kind == .ongoing }?.bigPictureIDs == [pictures[0].id])
        #expect(viewModel.sections.first { $0.kind == .completed }?.bigPictureIDs == [pictures[1].id])
        let remaining = viewModel.sections.first { $0.kind == .notStarted }?.bigPictureIDs ?? []
        #expect(remaining == Array(pictures.dropFirst(2)).map(\.id))
        // Header counts cover big-picture cards too.
        #expect(
            viewModel.sections.reduce(0) { $0 + $1.cardCount }
                == viewModel.stories.count + pictures.count
        )
    }

    @Test func sortModesCanBeAppliedAndRestored() throws {
        let (viewModel, _, stories) = try makeLibrary()
        viewModel.apply(sort: .catalog)
        #expect(viewModel.sections.map(\.kind) == [.catalog])
        #expect(viewModel.sections[0].storyIDs == stories.map(\.id))

        viewModel.apply(sort: .title)
        let titles = viewModel.sections[0].storyIDs.compactMap { viewModel.story(withID: $0)?.title }
        #expect(titles == titles.sorted { $0.localizedStandardCompare($1) == .orderedAscending })

        viewModel.apply(sort: .default)
        #expect(viewModel.sections.map(\.kind) == [.notStarted])
    }

    @Test func deviceColumnMatrixMatchesThePrototype() {
        let iphone = LibraryLayout.make(availableWidth: 402, height: 874, viewMode: .automatic)
        let duoOuter = LibraryLayout.make(availableWidth: 466, height: 678, viewMode: .automatic)
        let duoInner = LibraryLayout.make(availableWidth: 951, height: 669, viewMode: .automatic)
        let ipad = LibraryLayout.make(availableWidth: 1376, height: 1032, viewMode: .automatic)

        #expect(iphone.columnCount == 1)
        #expect(duoOuter.columnCount == 1)
        #expect(duoInner.columnCount == 2)
        #expect(ipad.columnCount == 4)
        #expect(duoInner.isFoldSafe)
        #expect(duoInner.columnCount.isMultiple(of: 2))
        #expect(duoInner.spacing == 32)
        #expect(!ipad.isFoldSafe)
        #expect(iphone.allowsSingleColumn)
        #expect(!ipad.allowsSingleColumn)
    }

    @Test func coverHeightAndSingleColumnFallback() {
        let phoneOne = LibraryLayout.make(availableWidth: 402, height: 874, viewMode: .single)
        let phoneTwo = LibraryLayout.make(availableWidth: 402, height: 874, viewMode: .double)
        let ipadSingle = LibraryLayout.make(availableWidth: 1376, height: 1032, viewMode: .single)
        let ipadDouble = LibraryLayout.make(availableWidth: 1376, height: 1032, viewMode: .double)
        let duo = LibraryLayout.make(availableWidth: 951, height: 669, viewMode: .automatic)

        // 0.48 reproduces the previous fixed 170pt cover on a 402pt iPhone.
        #expect(phoneOne.coverHeight > 170 && phoneOne.coverHeight < 180)
        #expect(phoneTwo.coverHeight == 120)
        #expect(phoneTwo.isNarrow)
        #expect(ipadSingle.columnCount == 2)
        #expect(ipadDouble.coverHeight == 240)
        #expect(duo.isCompact)
        #expect(duo.coverHeight > 200 && duo.coverHeight < 215)
    }

    @Test func displayAndSortPreferencesPersist() {
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        let store = SettingsStore(defaults: defaults)
        #expect(store.librarySortMode == .default)
        #expect(store.libraryViewMode == .automatic)

        store.librarySortMode = .title
        store.libraryViewMode = .double
        let reloaded = SettingsStore(defaults: defaults)
        #expect(reloaded.librarySortMode == .title)
        #expect(reloaded.libraryViewMode == .double)
    }

    private func unfinishedBoard() -> ActivePuzzle {
        ActivePuzzle(
            columns: 2,
            rows: 5,
            slots: [1, 0, 2, 3, 4, 5, 6, 7, 8, 9],
            moves: 1,
            seconds: 2,
            combo: 0,
            bestCombo: 0
        )
    }
}
