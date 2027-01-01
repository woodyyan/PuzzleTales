//
//  ScreenshotTests.swift
//  PuzzleTalesUITests
//
//  App Store screenshot automation: 6 languages x 12 scenes, one launch per
//  combination. Each capture is stored as an XCTAttachment named
//  "<lang>-<scene>" (lifetime .keepAlways); appstore/tools/extract-screenshots.py
//  pulls them out of the .xcresult into <lang>/<scene>.png.
//
//  Scenes are DEBUG launch fixtures in PuzzleTalesApp.swift
//  (`--screenshot-scene <name>`), seeded with in-memory progress, so runs are
//  deterministic and never touch player saves. Run on a 6.9" iPhone
//  simulator (iPhone 16 Pro Max, 1320x2868) for App Store-ready pixels.
//  See appstore/tools/SCREENSHOTS.md for the full command.
//

import XCTest

final class ScreenshotTests: XCTestCase {

    /// (attachment prefix, AppleLanguages value, AppleLocale value)
    private struct Language {
        let code: String
        let appleLanguages: String
        let appleLocale: String
    }

    private struct Scene {
        let name: String
        /// Accessibility identifier that proves the scene is on screen.
        let readyIdentifier: String
        /// Extra settle time for animations (hotspot breathing, board layout).
        let settleSeconds: TimeInterval
    }

    private static let scenes: [Scene] = [
        Scene(name: "library", readyIdentifier: "Puzzle Tales", settleSeconds: 1.5),
        Scene(name: "hotspot-underglow-03", readyIdentifier: "puzzle.completion.hotspot", settleSeconds: 1.5),
        Scene(name: "puzzle-underglow-05", readyIdentifier: "puzzle.piece-count", settleSeconds: 1.5),
        Scene(name: "detail-underglow", readyIdentifier: "story-detail.read", settleSeconds: 1.0),
        Scene(name: "reader-whale", readyIdentifier: "story-reader.caption.whale-06", settleSeconds: 1.0),
        Scene(name: "detail-balloon", readyIdentifier: "story-detail.read", settleSeconds: 1.0),
        Scene(name: "puzzle-summertrain-01", readyIdentifier: "puzzle.piece-count", settleSeconds: 1.5),
        Scene(name: "reader-underglow", readyIdentifier: "story-reader.caption.underglow-05", settleSeconds: 1.0),
        Scene(name: "detail-mill", readyIdentifier: "story-detail.read", settleSeconds: 1.0),
        Scene(name: "puzzle-cat-01", readyIdentifier: "puzzle.piece-count", settleSeconds: 1.5),
        Scene(name: "bigpicture-overview-town", readyIdentifier: "bigpicture.overview", settleSeconds: 1.5),
        Scene(name: "bigpicture-gallery-seapost", readyIdentifier: "bigpicture.gallery", settleSeconds: 1.5),
    ]

    override func setUpWithError() throws {
        continueAfterFailure = true
    }

    // One test per language keeps each run well under test-timeout limits
    // and lets a single language be re-shot on its own.
    @MainActor func testScreenshotsEnglish() { capture(language: Language(code: "en", appleLanguages: "en", appleLocale: "en_US")) }
    @MainActor func testScreenshotsSimplifiedChinese() { capture(language: Language(code: "zh-Hans", appleLanguages: "zh-Hans", appleLocale: "zh_CN")) }
    @MainActor func testScreenshotsTraditionalChinese() { capture(language: Language(code: "zh-Hant", appleLanguages: "zh-Hant", appleLocale: "zh_TW")) }
    @MainActor func testScreenshotsJapanese() { capture(language: Language(code: "ja", appleLanguages: "ja", appleLocale: "ja_JP")) }
    @MainActor func testScreenshotsKorean() { capture(language: Language(code: "ko", appleLanguages: "ko", appleLocale: "ko_KR")) }
    @MainActor func testScreenshotsGerman() { capture(language: Language(code: "de", appleLanguages: "de", appleLocale: "de_DE")) }

    @MainActor
    private func capture(language: Language) {
        XCUIDevice.shared.orientation = .portrait
        for scene in Self.scenes {
            let app = XCUIApplication()
            app.launchArguments = [
                "-AppleLanguages", "(\(language.appleLanguages))",
                "-AppleLocale", language.appleLocale,
                "--screenshot-scene", scene.name,
            ]
            app.launch()

            // "Puzzle Tales" is the library navigation-bar title, matched by
            // title rather than accessibility identifier.
            let ready = scene.readyIdentifier == "Puzzle Tales"
                ? app.navigationBars["Puzzle Tales"].firstMatch
                : app.descendants(matching: .any)[scene.readyIdentifier].firstMatch
            if !ready.waitForExistence(timeout: 20) {
                XCTFail("\(language.code)-\(scene.name): '\(scene.readyIdentifier)' never appeared")
            }
            // Let layout, image decoding and idle animations settle so the
            // capture is the steady-state screen, not a transition frame.
            Thread.sleep(forTimeInterval: scene.settleSeconds)

            let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            attachment.name = "\(language.code)-\(scene.name)"
            attachment.lifetime = .keepAlways
            add(attachment)

            app.terminate()
        }
    }
}
