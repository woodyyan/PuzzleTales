//
//  PuzzleTalesUITests.swift
//  PuzzleTalesUITests
//
//  Created by 颜松柏 on 2026/8/11.
//

import XCTest

final class PuzzleTalesUITests: XCTestCase {

    override func setUpWithError() throws {
        // Put setup code here. This method is called before the invocation of each test method in the class.

        // In UI tests it is usually best to stop immediately when a failure occurs.
        continueAfterFailure = false

        // In UI tests it’s important to set the initial state - such as interface orientation - required for your tests before they run. The setUp method is a good place to do this.
    }

    override func tearDownWithError() throws {
        // Put teardown code here. This method is called after the invocation of each test method in the class.
    }

    @MainActor
    func testExample() throws {
        // UI tests must launch the application that they test.
        let app = XCUIApplication()
        app.launch()

        // Use XCTAssert and related functions to verify your tests produce the correct results.
        // XCUIAutomation Documentation
        // https://developer.apple.com/documentation/xcuiautomation
    }

    @MainActor
    func testPuzzleBlocksBackSwipesAndRestoresNavigationAfterLeaving() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        // Existing isolated fixture: no changes to players' saves or entitlements.
        app.launchArguments = ["--screenshot-scene", "library"]
        app.launch()

        try XCTSkipIf(app.frame.width < 360 || app.frame.height < 720, "Requires a full-size portrait window")
        let hero = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "library.hero.")).firstMatch
        XCTAssertTrue(hero.waitForExistence(timeout: 12))
        let storyID = String(hero.identifier.dropFirst("library.hero.".count))
        hero.tap()

        let firstLevel = app.buttons["story-level.\(storyID)-01"]
        XCTAssertTrue(firstLevel.waitForExistence(timeout: 10))
        for _ in 0..<4 where !firstLevel.isHittable { app.swipeUp() }
        XCTAssertTrue(firstLevel.isHittable)
        firstLevel.tap()

        let pieces = app.descendants(matching: .any)["puzzle.piece-count"].firstMatch
        XCTAssertTrue(pieces.waitForExistence(timeout: 10))

        // Repeated edge swipes must not navigate away (deferral only blocks
        // the first attempt). Also exercise the iOS 26 content-area recognizer
        // from the HUD, without changing the puzzle.
        for _ in 0..<2 {
            swipeRight(in: app, fromX: 0.005, y: 0.45)
            XCTAssertTrue(pieces.exists, "Edge swipe exited the puzzle")
        }
        // Start just inside the leading margin, where the leftmost tiles
        // sit on a portrait iPhone, and drag across the board.
        swipeRight(in: app, fromX: 0.045, y: 0.45)
        XCTAssertTrue(pieces.exists, "Dragging a left-edge tile exited the puzzle")

        let hudY = (pieces.frame.midY - app.frame.minY) / app.frame.height
        swipeRight(in: app, fromX: 0.2, y: hudY)
        XCTAssertTrue(pieces.exists, "Content swipe exited the puzzle")

        // The native navigation bar back button is still present and works.
        let back = app.navigationBars.firstMatch.buttons.firstMatch
        XCTAssertTrue(back.exists)
        back.tap()
        XCTAssertTrue(firstLevel.waitForExistence(timeout: 10))

        // On the story detail page, normal edge navigation must work again.
        swipeRight(in: app, fromX: 0.005, y: 0.45)
        XCTAssertTrue(hero.waitForExistence(timeout: 10))
    }

    @MainActor
    func testHeroSkipsCompletedStoryAndChangesActionForProgress() {
        let app = XCUIApplication()
        func launch(_ scene: String) -> XCUIElement {
            app.launchArguments = ["--screenshot-scene", scene, "-AppleLanguages", "(en)"]
            app.launch()
            let hero = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "library.hero.")).firstMatch
            XCTAssertTrue(hero.waitForExistence(timeout: 12))
            return hero
        }

        var hero = launch("library")
        let newest = hero.identifier
        XCTAssertTrue(hero.label.contains("Start Exploring"))
        app.terminate()

        hero = launch("hero-in-progress")
        XCTAssertEqual(hero.identifier, newest)
        XCTAssertTrue(hero.label.contains("Continue Exploring"))
        app.terminate()

        hero = launch("hero-latest-completed")
        XCTAssertNotEqual(hero.identifier, newest)
        XCTAssertTrue(hero.label.contains("Start Exploring"))
        app.terminate()

        hero = launch("hero-all-completed")
        XCTAssertEqual(hero.identifier, newest)
        XCTAssertTrue(hero.label.contains("Story Collection"))
        XCTAssertFalse(hero.label.contains("Start Exploring"))
    }

    @MainActor
    private func swipeRight(in app: XCUIApplication, fromX: CGFloat, y: CGFloat) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: fromX, dy: y))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: y))
        start.press(forDuration: 0.04, thenDragTo: end, withVelocity: .fast, thenHoldForDuration: 0)
    }

    @MainActor
    func testCompletionActionsAppearAfterTheFinalMove() {
        let app = launchCompletionFixture("completion-last-move")
        solveLastMove(in: app)
        assertCompletionActions(in: app)
        XCTAssertTrue(app.descendants(matching: .any)["puzzle.completion.hotspot"].firstMatch.exists)
    }

    @MainActor
    func testCompletionActionsSurviveBackgroundAndReturn() {
        let app = launchCompletionFixture("completion-last-move")
        solveLastMove(in: app)
        XCUIDevice.shared.press(.home)
        app.activate()
        assertCompletionActions(in: app)
    }

    @MainActor
    func testCompletionReviewShowsAllActionsAndKeepsThemVisible() {
        let app = launchCompletionFixture("hotspot-underglow-03")
        assertCompletionActions(in: app)
        // Tapping the artwork/background must never hide the settled bar.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.12, dy: 0.35)).tap()
        assertCompletionActions(in: app)
    }

    @MainActor
    private func launchCompletionFixture(_ scene: String) -> XCUIApplication {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["--screenshot-scene", scene, "-AppleLanguages", "(en)"]
        app.launch()
        return app
    }

    @MainActor
    private func solveLastMove(in app: XCUIApplication) {
        let first = app.descendants(matching: .any)["puzzle.piece.1"].firstMatch
        let second = app.descendants(matching: .any)["puzzle.piece.0"].firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 10))
        XCTAssertTrue(second.waitForExistence(timeout: 10))
        let start = first.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let end = second.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.04, thenDragTo: end, withVelocity: .fast, thenHoldForDuration: 0)
    }

    @MainActor
    private func assertCompletionActions(in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        for id in ["puzzle.story-map", "puzzle.save-photo", "puzzle.replay", "puzzle.share"] {
            let button = app.buttons[id].firstMatch
            let ready = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "exists == true AND hittable == true AND enabled == true"),
                object: button
            )
            XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 10), .completed,
                           "\(id) never became available", file: file, line: line)
        }
    }

    @MainActor
    func testEndgameOpensAsSeventyPieces() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["--puzzle-endgame", "11"]
        app.launch()

        try XCTSkipIf(app.frame.width < 360 || app.frame.height < 720, "Requires a full-size portrait window")
        let pieces = app.descendants(matching: .any)["puzzle.piece-count"].firstMatch
        XCTAssertTrue(pieces.waitForExistence(timeout: 12))
        let expected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value ENDSWITH %@", "/70"), object: pieces)
        XCTAssertEqual(XCTWaiter.wait(for: [expected], timeout: 5), .completed, "Got \(pieces.value ?? "no HUD value")")
    }

    @MainActor
    func testStoryReaderIsDisabledBeforeFirstCompletion() {
        let app = launchStoryReader(with: 0)
        let entry = app.buttons["story-detail.read"]
        XCTAssertTrue(entry.waitForExistence(timeout: 10))
        XCTAssertFalse(entry.isEnabled)
        XCTAssertTrue(app.buttons["story-level.rooftopgarden-01"].isEnabled)
    }

    @MainActor
    func testStoryReaderStopsAtFiveAndContinuesToPuzzleSix() {
        let app = launchStoryReader(with: 5)
        let entry = app.buttons["story-detail.read"]
        XCTAssertTrue(entry.waitForExistence(timeout: 10))
        entry.tap()
        let close = app.buttons["story-reader.close"]
        XCTAssertTrue(close.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["story-reader.caption.rooftopgarden-01"].exists)
        let continueButton = app.buttons["story-reader.continue"]
        XCTAssertFalse(continueButton.exists)

        for page in 2...5 {
            swipeReaderLeft(in: app)
            let id = "story-reader.caption.rooftopgarden-0\(page)"
            XCTAssertTrue(app.staticTexts[id].waitForExistence(timeout: 4))
        }
        XCTAssertTrue(continueButton.waitForExistence(timeout: 4))
        swipeReaderLeft(in: app)
        XCTAssertTrue(continueButton.exists)
        XCTAssertFalse(app.staticTexts["story-reader.caption.rooftopgarden-06"].exists)
        continueButton.tap()
        XCTAssertTrue(app.descendants(matching: .any)["puzzle.piece-count"].firstMatch.waitForExistence(timeout: 10))
    }

    @MainActor
    func testFinalPuzzleOpensFullStoryFromTheBeginning() {
        let app = launchStoryReader(with: 12)
        let finalLevel = app.buttons["story-level.rooftopgarden-12"]
        for _ in 0..<8 where !finalLevel.isHittable { app.swipeUp() }
        XCTAssertTrue(finalLevel.isHittable)
        finalLevel.tap()

        let readFull = app.buttons["puzzle.read-full-story"]
        XCTAssertTrue(readFull.waitForExistence(timeout: 10))
        readFull.tap()
        XCTAssertTrue(app.staticTexts["story-reader.caption.rooftopgarden-01"].waitForExistence(timeout: 10))
        for page in 2...12 {
            swipeReaderLeft(in: app)
            let id = String(format: "story-reader.caption.rooftopgarden-%02d", page)
            XCTAssertTrue(app.staticTexts[id].waitForExistence(timeout: 4))
        }
        // The closing-credits page sits after the final artwork page.
        swipeReaderLeft(in: app)
        XCTAssertTrue(app.staticTexts["story-reader.end"].waitForExistence(timeout: 4))
        XCTAssertFalse(app.buttons["story-reader.continue"].exists)
        XCTAssertTrue(app.buttons["story-reader.return"].exists)
        app.buttons["story-reader.restart"].tap()
        XCTAssertTrue(app.staticTexts["story-reader.caption.rooftopgarden-01"].waitForExistence(timeout: 5))
    }

    @MainActor
    private func launchStoryReader(with completedCount: Int) -> XCUIApplication {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["--story-reader-progress", "\(completedCount)"]
        app.launch()
        return app
    }

    @MainActor
    private func swipeReaderLeft(in app: XCUIApplication) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.84, dy: 0.44))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.16, dy: 0.44))
        start.press(forDuration: 0.04, thenDragTo: end, withVelocity: .fast, thenHoldForDuration: 0)
    }

    @MainActor
    func testLaunchPerformance() throws {
        // This measures how long it takes to launch your application.
        measure(metrics: [XCTApplicationLaunchMetric()]) {
            XCUIApplication().launch()
        }
    }
}
