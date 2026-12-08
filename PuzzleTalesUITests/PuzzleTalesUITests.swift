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
    func testLaunchPerformance() throws {
        // This measures how long it takes to launch your application.
        measure(metrics: [XCTApplicationLaunchMetric()]) {
            XCUIApplication().launch()
        }
    }
}
