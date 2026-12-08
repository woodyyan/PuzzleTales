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
    
    private let imageStore = StoryImageStore()
    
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
        if let startIndex = debugEndgameIndex,
           let story = (try? StoryRepository().loadStories())?.first(where: { $0.id == "rooftopgarden" }),
           story.pages.indices.contains(startIndex) {
            NavigationStack {
                StoryPuzzleFlowView(story: story, startIndex: startIndex, imageStore: imageStore)
            }
            .environmentObject(debugProgressStore)
        } else {
            storyLibrary
        }
#else
        storyLibrary
#endif
    }

    private var storyLibrary: some View {
        StoryLibraryView(imageStore: imageStore)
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
#endif
}
