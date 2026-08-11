import Combine
import Foundation

final class SettingsStore: ObservableObject {
    @Published var hapticsEnabled: Bool {
        didSet { defaults.set(hapticsEnabled, forKey: Keys.hapticsEnabled) }
    }

    @Published var reduceMotion: Bool {
        didSet { defaults.set(reduceMotion, forKey: Keys.reduceMotion) }
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.hapticsEnabled = defaults.object(forKey: Keys.hapticsEnabled) as? Bool ?? true
        self.reduceMotion = defaults.object(forKey: Keys.reduceMotion) as? Bool ?? false
    }

    private enum Keys {
        static let hapticsEnabled = "puzzle-tales.settings.haptics-enabled"
        static let reduceMotion = "puzzle-tales.settings.reduce-motion"
    }
}
