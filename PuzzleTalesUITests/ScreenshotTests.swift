//
//  ScreenshotTests.swift
//  PuzzleTalesUITests
//
//  App Store screenshot automation: 6 languages x 12 scenes, one launch per
//  combination per device. Each capture is stored as an XCTAttachment named
//  "<lang>-<scene>" (lifetime .keepAlways); appstore/tools/run-screenshots.py
//  validates and extracts them into <device>/<lang>/<scene>.png.
//
//  Scenes are DEBUG launch fixtures in PuzzleTalesApp.swift
//  (`--screenshot-scene <name>`), seeded with in-memory progress, so runs are
//  isolated from player saves. The runner selects the device and orientation,
//  including both iPhone Duo displays, and validates actual PNG dimensions.
//  See appstore/tools/SCREENSHOTS.md for the full command.
//

import Foundation
import UIKit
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
        Scene(name: "library", readyIdentifier: "library.hero.", settleSeconds: 1.5),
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
        continueAfterFailure = false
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
        let environment = ProcessInfo.processInfo.environment
        let orientation = environment["SCREENSHOT_ORIENTATION"] ?? "portrait"
        switch orientation {
        case "portrait": XCUIDevice.shared.orientation = .portrait
        case "landscape": XCUIDevice.shared.orientation = .landscapeLeft
        // The Duo's actual folded/unfolded pose is set in Device Hub.
        case "current": break
        default: XCTFail("Unknown screenshot orientation: \(orientation)"); return
        }
        let allowedSizes = Set((environment["SCREENSHOT_ALLOWED_SIZES"] ?? "")
            .split(separator: ",").map(String.init))

        for scene in Self.scenes {
            let app = XCUIApplication()
            app.launchArguments = [
                "-AppleLanguages", "(\(language.appleLanguages))",
                "-AppleLocale", language.appleLocale,
                "--screenshot-scene", scene.name,
            ]
            app.launch()

            defer { app.terminate() }

            // The redesigned library has an empty navbar title. Match its
            // real hero card instead, independent of language or story title.
            let ready = scene.name == "library"
                ? app.descendants(matching: .any).matching(
                    NSPredicate(format: "identifier BEGINSWITH %@", scene.readyIdentifier)
                ).firstMatch
                : app.descendants(matching: .any)[scene.readyIdentifier].firstMatch
            guard ready.waitForExistence(timeout: 30) else {
                XCTFail("\(language.code)-\(scene.name): '\(scene.readyIdentifier)' never appeared")
                return
            }
            // Let layout, image decoding and idle animations settle so the
            // capture is the steady-state screen, not a transition frame.
            Thread.sleep(forTimeInterval: scene.settleSeconds)

            guard ready.exists else {
                XCTFail("\(language.code)-\(scene.name): scene disappeared before capture")
                return
            }
            guard let png = capturePNG(in: app, allowedSizes: allowedSizes,
                                       requestedOrientation: orientation,
                                       name: "\(language.code)-\(scene.name)") else { return }
            let attachment = XCTAttachment(data: png, uniformTypeIdentifier: "public.png")
            attachment.name = "\(language.code)-\(scene.name)"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }

    /// The iOS 27.3 simulator can return a portrait-ordered physical-screen
    /// PNG even when the iPad interface has rotated. Prefer a genuine correctly
    /// oriented capture; normalize orientation only when the evidence allows it.
    @MainActor
    private func capturePNG(in app: XCUIApplication, allowedSizes: Set<String>,
                            requestedOrientation: String, name: String) -> Data? {
        let screen = XCUIScreen.main.screenshot()
        let raw = screen.pngRepresentation
        if allowedSizes.isEmpty || ScreenshotPNG.matches(raw, allowedSizes: allowedSizes) {
            return raw
        }

        // UIImage may carry the screenshot's native orientation even when the
        // encoded physical pixels are still arranged in portrait order.
        if screen.image.imageOrientation != .up,
           let corrected = ScreenshotPNG.uprightPNG(screen.image, orientation: screen.image.imageOrientation),
           ScreenshotPNG.matches(corrected, allowedSizes: allowedSizes) {
            print("\(name): normalized native screen image orientation")
            return corrected
        }

        // XCTest can capture the app itself in interface coordinates. Accept
        // this only at the full requested native screen dimensions.
        let appShot = app.screenshot()
        let appPNG = appShot.pngRepresentation
        if ScreenshotPNG.matches(appPNG, allowedSizes: allowedSizes) {
            print("\(name): using full-size app screenshot instead of physical screen")
            return appPNG
        }
        if appShot.image.imageOrientation != .up,
           let corrected = ScreenshotPNG.uprightPNG(appShot.image, orientation: appShot.image.imageOrientation),
           ScreenshotPNG.matches(corrected, allowedSizes: allowedSizes) {
            print("\(name): normalized app screenshot orientation")
            return corrected
        }

        // Last resort for an explicitly requested landscape interface only:
        // never rotate a genuinely portrait UI, crop/resize, or accept a
        // different display. A rotated PNG must have exactly the target pixels.
        let appFrame = app.frame
        let windowFrame = app.windows.firstMatch.exists ? app.windows.firstMatch.frame : .zero
        let interfaceIsLandscape = appFrame.width > appFrame.height ||
            windowFrame.width > windowFrame.height
        if requestedOrientation == "landscape", interfaceIsLandscape,
           ScreenshotPNG.transposedMatches(raw, allowedSizes: allowedSizes),
           let turn = ScreenshotPNG.landscapeCorrection(for: XCUIDevice.shared.orientation),
           let corrected = ScreenshotPNG.uprightPNG(screen.image, orientation: turn),
           ScreenshotPNG.matches(corrected, allowedSizes: allowedSizes) {
            print("\(name): oriented the verified landscape UI's native pixels (\(ScreenshotPNG.size(raw) ?? "?") → \(ScreenshotPNG.size(corrected) ?? "?"))")
            return corrected
        }

        // Preserve evidence on failure, without naming these files like
        // successful captures (the extractor ignores diagnostic attachments).
        let diagnostic = XCTAttachment(screenshot: screen)
        diagnostic.name = "diagnostic-screen-\(name)"
        diagnostic.lifetime = .keepAlways
        add(diagnostic)
        let appDiagnostic = XCTAttachment(screenshot: appShot)
        appDiagnostic.name = "diagnostic-app-\(name)"
        appDiagnostic.lifetime = .keepAlways
        add(appDiagnostic)
        XCTFail("\(name): wrong display size: screen=\(ScreenshotPNG.size(raw) ?? "unknown"), app=\(ScreenshotPNG.size(appPNG) ?? "unknown"), app frame=\(appFrame), window frame=\(windowFrame), device orientation=\(XCUIDevice.shared.orientation.rawValue); expected \(allowedSizes.sorted())")
        return nil
    }
}

// MARK: - Native screenshot normalization
// Kept in this existing test source so every screenshot build compiles it
// with its call sites, even when Xcode has not discovered new source files.

/// Orientation normalization for true native screenshot pixels. Never resize
/// an incompatible display or generate a screenshot from a mockup.
@MainActor
enum ScreenshotPNG {
    /// PNG IHDR contains the actual encoded pixel width and height.
    static func size(_ data: Data) -> String? {
        let bytes = Array(data.prefix(24))
        guard bytes.count == 24,
              Array(bytes.prefix(8)) == [137, 80, 78, 71, 13, 10, 26, 10],
              Array(bytes[12..<16]) == [73, 72, 68, 82] else { return nil }
        func read(_ start: Int) -> UInt32 {
            bytes[start..<(start + 4)].reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
        }
        return "\(read(16))x\(read(20))"
    }

    static func matches(_ data: Data, allowedSizes: Set<String>) -> Bool {
        guard let size = size(data) else { return false }
        return allowedSizes.contains(size)
    }

    static func transposedMatches(_ data: Data, allowedSizes: Set<String>) -> Bool {
        guard let size = size(data) else { return false }
        let parts = size.split(separator: "x")
        guard parts.count == 2 else { return false }
        return allowedSizes.contains("\(parts[1])x\(parts[0])")
    }

    /// Device orientation is physical, not UIInterfaceOrientation (which
    /// reverses the landscape names). A device with its bottom on the right
    /// needs a counterclockwise quarter-turn of portrait-ordered pixels.
    static func landscapeCorrection(for orientation: UIDeviceOrientation) -> UIImage.Orientation? {
        switch orientation {
        case .landscapeLeft: return .left
        case .landscapeRight: return .right
        default: return nil
        }
    }

    /// Apply a specified EXIF/UIImage orientation at exactly 1 pixel per unit.
    /// No interpolation by scaling and no cropping/padding of the source.
    static func uprightPNG(_ image: UIImage, orientation: UIImage.Orientation) -> Data? {
        guard let cg = image.cgImage else { return nil }
        let swap: Bool
        switch orientation {
        case .left, .right, .leftMirrored, .rightMirrored: swap = true
        default: swap = false
        }
        let measured = CGSize(width: CGFloat(swap ? cg.height : cg.width),
                              height: CGFloat(swap ? cg.width : cg.height))
        let drawable = UIImage(cgImage: cg, scale: 1, orientation: orientation)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: measured, format: format).pngData { _ in
            drawable.draw(in: CGRect(origin: .zero, size: measured))
        }
    }
}
