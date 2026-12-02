import Foundation
import UIKit

enum StoryRepositoryError: LocalizedError, Equatable {
    case missingCatalog
    case invalidCatalog
    case emptyStory(String)
    case duplicateLevelID(String)
    case missingImage(String)

    var errorDescription: String? {
        switch self {
        case .missingCatalog:
            return String(localized: "The bundled story catalog could not be found.")
        case .invalidCatalog:
            return String(localized: "The bundled story catalog is not valid.")
        case .emptyStory(let storyID):
            return String(localized: "Story \(storyID) does not contain any puzzle pages.")
        case .duplicateLevelID(let levelID):
            return String(localized: "Puzzle level \(levelID) is declared more than once.")
        case .missingImage(let path):
            return String(localized: "The image resource \(path) could not be found.")
        }
    }
}

final class StoryRepository {
    private let bundle: Bundle
    private let decoder: JSONDecoder

    init(bundle: Bundle = .main, decoder: JSONDecoder = JSONDecoder()) {
        self.bundle = bundle
        self.decoder = decoder
    }

    func loadStories() throws -> [Story] {
        guard let url = bundle.url(forResource: "stories", withExtension: "json", subdirectory: "GameContent") else {
            throw StoryRepositoryError.missingCatalog
        }

        do {
            let data = try Data(contentsOf: url)
            let catalog = try decoder.decode(StoryCatalog.self, from: data)
            try validate(catalog.stories)
            return catalog.stories
        } catch let error as StoryRepositoryError {
            throw error
        } catch {
            throw StoryRepositoryError.invalidCatalog
        }
    }

    func resourceURL(for path: String) -> URL? {
        bundle.resourceURL?.appendingPathComponent(path)
    }

    private func validate(_ stories: [Story]) throws {
        var levelIDs = Set<String>()

        for story in stories {
            guard !story.pages.isEmpty else {
                throw StoryRepositoryError.emptyStory(story.id)
            }

            for page in story.pages {
                guard levelIDs.insert(page.id).inserted else {
                    throw StoryRepositoryError.duplicateLevelID(page.id)
                }

                guard resourceURL(for: page.imageName) != nil else {
                    throw StoryRepositoryError.missingImage(page.imageName)
                }
            }
        }
    }
}

final class StoryImageStore {
    private let repository: StoryRepository
    private let cache = NSCache<NSString, UIImage>()

    init(repository: StoryRepository = StoryRepository()) {
        self.repository = repository
    }

    func image(named path: String) -> UIImage? {
        let key = path as NSString
        if let cached = cache.object(forKey: key) {
            return cached
        }

        guard
            let url = repository.resourceURL(for: path),
            let image = UIImage(contentsOfFile: url.path)
        else {
            return nil
        }

        cache.setObject(image, forKey: key)
        return image
    }
}