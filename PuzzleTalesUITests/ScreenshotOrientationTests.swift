import UIKit
import XCTest

/// Does not launch the app, and isn't part of the ScreenshotTests-only run.
final class ScreenshotOrientationTests: XCTestCase {
    @MainActor
    func testQuarterTurnPreservesNativePixelsAndRejectsDifferentDisplays() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let image = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 12), format: format).image { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 8, height: 12))
        }
        let original = try XCTUnwrap(image.pngData())
        XCTAssertEqual(ScreenshotPNG.size(original), "8x12")
        XCTAssertFalse(ScreenshotPNG.matches(original, allowedSizes: ["12x8"]))
        XCTAssertTrue(ScreenshotPNG.transposedMatches(original, allowedSizes: ["12x8"]))
        XCTAssertFalse(ScreenshotPNG.transposedMatches(original, allowedSizes: ["13x8"]))
        XCTAssertNil(ScreenshotPNG.landscapeCorrection(for: .portrait))

        for orientation in [UIDeviceOrientation.landscapeLeft, .landscapeRight] {
            let turn = try XCTUnwrap(ScreenshotPNG.landscapeCorrection(for: orientation))
            let rotated = try XCTUnwrap(ScreenshotPNG.uprightPNG(image, orientation: turn))
            XCTAssertTrue(ScreenshotPNG.matches(rotated, allowedSizes: ["12x8"]))
            XCTAssertFalse(ScreenshotPNG.matches(rotated, allowedSizes: ["8x12"]))
        }
    }
}
