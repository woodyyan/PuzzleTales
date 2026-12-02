import Combine
import Foundation

final class ProgressStore: ObservableObject {
    @Published private(set) var snapshot: ProgressSnapshot

    private let defaults: UserDefaults
    private let storageKey: String
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(
        defaults: UserDefaults = .standard,
        storageKey: String = "puzzle-tales.progress.v1"
    ) {
        self.defaults = defaults
        self.storageKey = storageKey

        guard
            let data = defaults.data(forKey: storageKey),
            let snapshot = try? decoder.decode(ProgressSnapshot.self, from: data)
        else {
            self.snapshot = .empty
            return
        }

        self.snapshot = snapshot
    }

    func stars(for levelID: String) -> Int {
        snapshot.starsByLevelID[levelID] ?? 0
    }

    func isCompleted(_ levelID: String) -> Bool {
        stars(for: levelID) > 0
    }

    func isUnlocked(levelIndex: Int, in story: Story) -> Bool {
        guard story.pages.indices.contains(levelIndex) else { return false }
        guard levelIndex > 0 else { return true }
        return isCompleted(story.pages[levelIndex - 1].id)
    }

    func completedCount(in story: Story) -> Int {
        story.pages.filter { isCompleted($0.id) }.count
    }

    func bestCombo(for levelID: String) -> Int {
        snapshot.bestComboByLevelID[levelID] ?? 0
    }

    /// Stores the result and reports whether it is a new combo record.
    @discardableResult
    func recordBestCombo(levelID: String, combo: Int) -> Bool {
        guard !levelID.isEmpty, combo > 0 else { return false }
        guard combo > self.bestCombo(for: levelID) else { return false }
        snapshot.bestComboByLevelID[levelID] = combo
        persist()
        return true
    }

    func recordCompletion(levelID: String, stars: Int) {
        guard !levelID.isEmpty else { return }
        let normalizedStars = min(max(stars, 1), 3)
        let currentStars = self.stars(for: levelID)
        guard normalizedStars > currentStars else { return }

        snapshot.starsByLevelID[levelID] = normalizedStars
        persist()
    }

    func resetAll() {
        snapshot = .empty
        defaults.removeObject(forKey: storageKey)
    }

    private func persist() {
        guard let data = try? encoder.encode(snapshot) else { return }
        defaults.set(data, forKey: storageKey)
    }
}