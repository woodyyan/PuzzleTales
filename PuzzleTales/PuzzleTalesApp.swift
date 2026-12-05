//
//  PuzzleTalesApp.swift
//  PuzzleTales
//
//  Created by 颜松柏 on 2026/8/11.
//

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
            StoryLibraryView(imageStore: imageStore)
                .environmentObject(progressStore)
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
}
