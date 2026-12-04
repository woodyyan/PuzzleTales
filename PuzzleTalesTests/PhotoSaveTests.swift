import Foundation
import Testing
import UIKit
@testable import PuzzleTales

struct PhotoSaveTests {
    private static let pngSignature: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]

    /// Regression: bundled artwork is WebP, which Photos refuses to write
    /// (`unsupported output file format 'org.webmproject.webp'`).
    @Test func bundledWebPArtworkEncodesAsPngForPhotos() throws {
        let stories = try StoryRepository().loadStories()
        let path = try #require(stories.first?.pages.first?.imageName)
        let image = try #require(StoryImageStore().image(named: path))

        let data = try #require(PhotoLibrarySaver.encodedData(from: image))
        #expect(Array(data.prefix(8)) == Self.pngSignature)
        #expect(data.count > 1_000)
    }

    @Test func ordinaryUIImageAlsoEncodesAsPng() throws {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).image { context in
            UIColor.systemBlue.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        }

        let data = try #require(PhotoLibrarySaver.encodedData(from: image))
        #expect(Array(data.prefix(8)) == Self.pngSignature)
    }

    @Test func encodingFailureHasLocalizedDescription() {
        #expect(PhotoSaveError.imageEncodingFailed.errorDescription?.isEmpty == false)
    }
}
