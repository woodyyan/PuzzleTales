import Foundation
import Combine

@MainActor
final class LibraryViewModel: ObservableObject {
    @Published private(set) var stories: [Story] = []
    @Published private(set) var loadError: String?

    private let repository: StoryRepository

    init() {
        repository = StoryRepository()
    }

    init(repository: StoryRepository) {
        self.repository = repository
    }

    func load() {
        do {
            stories = try repository.loadStories()
            loadError = nil
        } catch {
            stories = []
            loadError = error.localizedDescription
        }
    }
}
