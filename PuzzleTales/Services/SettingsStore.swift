import Combine
import Foundation

final class SettingsStore: ObservableObject {
    @Published var hapticsEnabled: Bool {
        didSet { defaults.set(hapticsEnabled, forKey: Keys.hapticsEnabled) }
    }

    @Published var soundEnabled: Bool {
        didSet { defaults.set(soundEnabled, forKey: Keys.soundEnabled) }
    }

    @Published var musicEnabled: Bool {
        didSet { defaults.set(musicEnabled, forKey: Keys.musicEnabled) }
    }

    @Published var reduceMotion: Bool {
        didSet { defaults.set(reduceMotion, forKey: Keys.reduceMotion) }
    }

    @Published var librarySortMode: LibrarySortMode {
        didSet { defaults.set(librarySortMode.rawValue, forKey: Keys.librarySortMode) }
    }

    @Published var libraryViewMode: LibraryViewMode {
        didSet { defaults.set(libraryViewMode.rawValue, forKey: Keys.libraryViewMode) }
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.hapticsEnabled = defaults.object(forKey: Keys.hapticsEnabled) as? Bool ?? true
        self.soundEnabled = defaults.object(forKey: Keys.soundEnabled) as? Bool ?? true
        self.musicEnabled = defaults.object(forKey: Keys.musicEnabled) as? Bool ?? true
        self.reduceMotion = defaults.object(forKey: Keys.reduceMotion) as? Bool ?? false
        self.librarySortMode = defaults.string(forKey: Keys.librarySortMode)
            .flatMap(LibrarySortMode.init(rawValue:)) ?? .default
        self.libraryViewMode = defaults.string(forKey: Keys.libraryViewMode)
            .flatMap(LibraryViewMode.init(rawValue:)) ?? .automatic
    }

    private enum Keys {
        static let hapticsEnabled = "puzzle-tales.settings.haptics-enabled"
        static let soundEnabled = "puzzle-tales.settings.sound-enabled"
        static let musicEnabled = "puzzle-tales.settings.music-enabled"
        static let reduceMotion = "puzzle-tales.settings.reduce-motion"
        static let librarySortMode = "puzzle-tales.settings.library-sort-mode"
        static let libraryViewMode = "puzzle-tales.settings.library-view-mode"
    }
}