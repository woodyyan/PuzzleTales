//
//  PuzzleTalesApp.swift
//  PuzzleTales
//
//  Created by 颜松柏 on 2026/8/11.
//

import Foundation
import SwiftUI
import SwiftData

@main
struct PuzzleTalesApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var progressStore = ProgressStore()
    @StateObject private var settingsStore = SettingsStore()
    @StateObject private var entitlementStore = Self.makeEntitlementStore()
    
    private let imageStore = StoryImageStore()

    /// Screenshot runs get in-memory grandfathered entitlements so
    /// captures show no locks and real defaults are never touched.
    private static func makeEntitlementStore() -> EntitlementStore {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--screenshot-scene") {
            return EntitlementStore(defaults: nil, grandfatheredOverride: true)
        }
        #endif
        return EntitlementStore()
    }
    
    var sharedModelContainer: ModelContainer = {
        let schema = Schema([
            Item.self,
        ])
        let modelConfiguration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)

        do {
            return try ModelContainer(for: schema, configurations: [modelConfiguration])
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()

    var body: some Scene {
        WindowGroup {
            rootView
                .environmentObject(settingsStore)
                .environmentObject(entitlementStore)
                .task {
                    // Screenshot fixtures use in-memory entitlements and
                    // must not touch the real store or its defaults.
                    #if DEBUG
                    if debugScreenshotScene == nil {
                        entitlementStore.start()
                    }
                    #else
                    entitlementStore.start()
                    #endif
                }
                .appScreenBackground()
                .onChange(of: scenePhase) { oldPhase, newPhase in
                    if newPhase == .background {
                        SoundService.shared.setPlaybackActive(false)
                    } else if newPhase == .active, oldPhase != .active {
                        SoundService.shared.setPlaybackActive(true)
                    }
                }
        }
        .modelContainer(sharedModelContainer)
    }

    @ViewBuilder private var rootView: some View {
#if DEBUG
        if let scene = debugScreenshotScene {
            ScreenshotSceneView(scene: scene, imageStore: imageStore)
        } else if let startIndex = debugEndgameIndex,
           let story = (try? StoryRepository().loadStories())?.first(where: { $0.id == "rooftopgarden" }),
           story.pages.indices.contains(startIndex) {
            NavigationStack {
                StoryPuzzleFlowView(story: story, startIndex: startIndex, imageStore: imageStore)
            }
            .environmentObject(debugProgressStore)
        } else if let count = debugStoryReaderCompletedCount,
                  let story = (try? StoryRepository().loadStories())?.first(where: { $0.id == "rooftopgarden" }) {
            DebugStoryReaderFixture(story: story, imageStore: imageStore, completedCount: count)
        } else {
            storyLibrary
        }
#else
        storyLibrary
#endif
    }

    private var storyLibrary: some View {
        StoryLibraryView(imageStore: imageStore, progressStore: progressStore)
            .environmentObject(progressStore)
    }

#if DEBUG
    @StateObject private var debugProgressStore = ProgressStore(defaults: nil)

    private var debugEndgameIndex: Int? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let flag = arguments.firstIndex(of: "--puzzle-endgame"),
              arguments.indices.contains(flag + 1),
              let page = Int(arguments[flag + 1]), (11...12).contains(page) else { return nil }
        return page - 1
    }

    private var debugStoryReaderCompletedCount: Int? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let flag = arguments.firstIndex(of: "--story-reader-progress"),
              arguments.indices.contains(flag + 1) else { return nil }
        return Int(arguments[flag + 1])
    }

    /// App Store screenshot automation (ScreenshotTests): one scene per launch,
    /// e.g. `--screenshot-scene hotspot-underglow-03`. See ScreenshotScene.
    private var debugScreenshotScene: String? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let flag = arguments.firstIndex(of: "--screenshot-scene"),
              arguments.indices.contains(flag + 1) else { return nil }
        return arguments[flag + 1]
    }
#endif
}

#if DEBUG
/// Seeds an isolated in-memory story without changing any player saves.
private struct DebugStoryReaderFixture: View {
    @StateObject private var progressStore: ProgressStore
    let story: Story
    let imageStore: StoryImageStore

    init(story: Story, imageStore: StoryImageStore, completedCount: Int) {
        self.story = story
        self.imageStore = imageStore
        _progressStore = StateObject(wrappedValue: Self.makeProgress(story: story, count: completedCount))
    }

    var body: some View {
        NavigationStack {
            StoryDetailView(story: story, imageStore: imageStore)
        }
        .environmentObject(progressStore)
        .environmentObject(EntitlementStore(defaults: nil, grandfatheredOverride: true))
    }

    private static func makeProgress(story: Story, count: Int) -> ProgressStore {
        let store = ProgressStore(defaults: nil)
        for page in story.pages.prefix(max(0, count)) {
            store.recordCompletion(levelID: page.id, stars: 1)
        }
        return store
    }
}
#endif

#if DEBUG
/// One App Store screenshot scene, launched via `--screenshot-scene <name>`
/// by PuzzleTalesUITests/ScreenshotTests. Everything is seeded into an
/// in-memory ProgressStore (defaults: nil) and a throwaway settings suite,
/// so a screenshot run never reads or writes player saves or real settings.
///
/// The hotspot completion shot needs no special engine support: seeding the
/// page as completed makes PuzzleViewModel open it in review mode
/// (`presentCompletedPuzzle(reviewing: true)`), and CompletionOverlay then
/// settles immediately with the glowing hotspot disc + hint capsule visible.
private struct ScreenshotSceneView: View {
    @StateObject private var progressStore: ProgressStore
    @StateObject private var settingsStore: SettingsStore
    @StateObject private var entitlementStore = EntitlementStore(
        defaults: nil,
        grandfatheredOverride: true
    )
    let scene: String
    let imageStore: StoryImageStore
    private let stories: [Story]
    private let bigPictures: [BigPicture]

    init(scene: String, imageStore: StoryImageStore) {
        self.scene = scene
        self.imageStore = imageStore
        let loaded = (try? StoryRepository().loadStories()) ?? []
        self.stories = loaded
        let pictures = BigPictureRepository.load()
        self.bigPictures = pictures
        _progressStore = StateObject(wrappedValue: Self.makeProgress(scene: scene, stories: loaded, bigPictures: pictures))
        _settingsStore = StateObject(wrappedValue: Self.makeSettings())
    }

    var body: some View {
        Group {
            switch scene {
            case "detail-underglow":
                detail(storyID: "underglow")
            case "detail-balloon":
                detail(storyID: "balloon")
            case "detail-mill":
                detail(storyID: "mill")
            case "puzzle-underglow-05":
                puzzle(storyID: "underglow", pageIndex: 4)
            case "puzzle-summertrain-01":
                puzzle(storyID: "summertrain", pageIndex: 0)
            case "puzzle-cat-01":
                puzzle(storyID: "cat", pageIndex: 0)
            case "completion-last-move":
                // Regression fixture: one known swap away from completion.
                puzzle(storyID: "underglow", pageIndex: 2)
            case "hotspot-underglow-03":
                // Seeded complete below -> review-mode completion page with
                // the floating hotspot disc and hint capsule.
                puzzle(storyID: "underglow", pageIndex: 2)
            case "reader-whale":
                reader(storyID: "whale", pageIndex: 5)
            case "reader-underglow":
                reader(storyID: "underglow", pageIndex: 4)
            case "bigpicture-overview-town":
                // Seeded 5/9 below (centre still locked): lit cells beside
                // drifting white clouds over the unfinished ones.
                bigPictureOverview(pictureID: "town")
            case "bigpicture-gallery-seapost":
                // Seeded 9/9 below: full-screen admiration mode.
                bigPictureGallery(pictureID: "seapost")
            default:
                // "library" and anything unknown: the story library.
                StoryLibraryView(imageStore: imageStore, progressStore: progressStore)
            }
        }
        .environmentObject(progressStore)
        .environmentObject(settingsStore)
        .environmentObject(entitlementStore)
    }

    @ViewBuilder private func detail(storyID: String) -> some View {
        if let story = story(storyID) {
            NavigationStack {
                StoryDetailView(story: story, imageStore: imageStore)
            }
        }
    }

    @ViewBuilder private func puzzle(storyID: String, pageIndex: Int) -> some View {
        if let story = story(storyID), story.pages.indices.contains(pageIndex) {
            NavigationStack {
                StoryPuzzleFlowView(story: story, startIndex: pageIndex, imageStore: imageStore)
            }
        }
    }

    @ViewBuilder private func reader(storyID: String, pageIndex: Int) -> some View {
        if let story = story(storyID), story.pages.indices.contains(pageIndex) {
            StoryReaderView(
                story: story,
                imageStore: imageStore,
                progressStore: progressStore,
                initialPageID: story.pages[pageIndex].id
            ) { _ in }
        }
    }

    @ViewBuilder private func bigPictureOverview(pictureID: String) -> some View {
        if let picture = bigPictures.first(where: { $0.id == pictureID }) {
            NavigationStack {
                BigPictureOverviewView(picture: picture, imageStore: imageStore)
            }
        }
    }

    @ViewBuilder private func bigPictureGallery(pictureID: String) -> some View {
        if let picture = bigPictures.first(where: { $0.id == pictureID }) {
            BigPictureGalleryView(picture: picture, imageStore: imageStore)
        }
    }

    private func story(_ id: String) -> Story? {
        stories.first { $0.id == id }
    }

    /// Completed-page counts to seed per scene. Puzzle scenes seed the pages
    /// before the target; the hotspot scene also seeds its target page.
    private static func seedCounts(scene: String) -> [String: Int] {
        switch scene {
        case "library":
            // Ongoing section on top (Continue + Explore badges), one
            // completed story below the fold.
            return ["underglow": 5, "balloon": 3, "cat": 2, "whale": 12]
        case "detail-underglow": return ["underglow": 5]
        case "detail-balloon": return ["balloon": 3]
        case "detail-mill": return ["mill": 4]
        case "puzzle-underglow-05": return ["underglow": 4]
        case "completion-last-move": return ["underglow": 2]
        case "hotspot-underglow-03": return ["underglow": 3]
        case "reader-whale": return ["whale": 12]
        case "reader-underglow": return ["underglow": 12]
        default: return [:]
        }
    }

    /// Big-picture cells to seed per scene (in-memory store, independent
    /// big-picture key). Overview seeds 5 of 9 with the centre (index 4)
    /// still locked; gallery seeds all 9.
    private static func seedBigPictureCells(scene: String) -> [String: [Int]] {
        switch scene {
        case "bigpicture-overview-town": return ["town": [0, 1, 2, 3, 5]]
        case "bigpicture-gallery-seapost": return ["seapost": Array(0..<BigPicture.cellCount)]
        default: return [:]
        }
    }

    private static func makeProgress(scene: String, stories: [Story], bigPictures: [BigPicture]) -> ProgressStore {
        let store = ProgressStore(defaults: nil)
        for (pictureID, cells) in seedBigPictureCells(scene: scene) {
            guard let picture = bigPictures.first(where: { $0.id == pictureID }) else { continue }
            for cell in cells {
                store.markCellCompleted(cell, for: picture)
            }
        }
        // Isolated UI regression fixtures; never modify real progress.
        if scene == "hero-latest-completed", let latest = stories.last {
            for page in latest.pages {
                store.recordCompletion(levelID: page.id, stars: 1)
            }
        } else if scene == "hero-in-progress", let latest = stories.last,
                  let first = latest.pages.first {
            store.recordCompletion(levelID: first.id, stars: 1)
        } else if scene == "hero-all-completed" {
            for story in stories {
                for page in story.pages {
                    store.recordCompletion(levelID: page.id, stars: 1)
                }
            }
        }
        for (storyID, count) in seedCounts(scene: scene) {
            guard let story = stories.first(where: { $0.id == storyID }) else { continue }
            for (index, page) in story.pages.prefix(count).enumerated() {
                if scene == "hotspot-underglow-03", index == count - 1 {
                    // A believable finished run for the completion stats.
                    store.recordResult(levelID: page.id, stars: 3, moves: 42, seconds: 186, bestCombo: 8)
                    store.recordBestCombo(levelID: page.id, combo: 8)
                } else {
                    store.recordCompletion(levelID: page.id, stars: index % 3 == 1 ? 2 : 3)
                }
            }
        }
        if scene == "completion-last-move",
           let story = stories.first(where: { $0.id == "underglow" }),
           story.pages.indices.contains(2) {
            store.saveActivePuzzle(
                ActivePuzzle(columns: 3, rows: 3, slots: [1, 0, 2, 3, 4, 5, 6, 7, 8],
                             moves: 8, seconds: 30, combo: 0, bestCombo: 2),
                for: story.pages[2].id
            )
        }
        return store
    }

    /// Silent, deterministic settings in a throwaway suite: no music or
    /// sound during capture, default sort, automatic library layout.
    private static func makeSettings() -> SettingsStore {
        let defaults = UserDefaults(suiteName: "puzzle-tales.screenshot-fixture") ?? .standard
        let store = SettingsStore(defaults: defaults)
        store.musicEnabled = false
        store.soundEnabled = false
        store.hapticsEnabled = false
        store.reduceMotion = false
        store.librarySortMode = .default
        store.libraryViewMode = .automatic
        return store
    }
}
#endif
