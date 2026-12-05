import Foundation
import Testing
import UIKit
import SwiftUI
@testable import PuzzleTales

struct ReservedRegionLayoutTests {
    private let size = CGSize(width: 800, height: 600)

    private func region(_ rect: CGRect, margins: EdgeInsets = EdgeInsets()) -> AvoidedRegion {
        AvoidedRegion(frame: rect, margins: margins)
    }

    @Test func noReservedRegionLeavesTheFullSpace() {
        let insets = ReservedRegionLayout.insets(size: size, avoiding: [])
        #expect(insets.top == 0)
        #expect(insets.leading == 0)
        #expect(insets.bottom == 0)
        #expect(insets.trailing == 0)
    }

    @Test func verticalFoldKeepsContentOnTheLargerSide() {
        let insets = ReservedRegionLayout.insets(
            size: size,
            avoiding: [region(CGRect(x: 380, y: 0, width: 40, height: 600),
                              margins: EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20))]
        )
        // Left side is 360 wide, right side is 360 wide; the tie keeps the
        // leading side, which is the stable choice for a centered board.
        #expect(insets.leading == 0)
        #expect(insets.trailing == 440)
        #expect(insets.top == 0)
        #expect(insets.bottom == 0)
    }

    @Test func verticalFoldPrefersTheWiderSide() {
        let insets = ReservedRegionLayout.insets(
            size: size,
            avoiding: [region(CGRect(x: 300, y: 0, width: 40, height: 600))]
        )
        #expect(insets.leading == 340)
        #expect(insets.trailing == 0)
    }

    @Test func horizontalFoldPrefersTheTallerSide() {
        let insets = ReservedRegionLayout.insets(
            size: size,
            avoiding: [region(CGRect(x: 0, y: 400, width: 800, height: 20))]
        )
        #expect(insets.top == 0)
        #expect(insets.bottom == 200)
    }

    @Test func smallOcclusionIsInsetRatherThanSplittingTheScreen() {
        let insets = ReservedRegionLayout.insets(
            size: size,
            avoiding: [region(CGRect(x: 740, y: 0, width: 60, height: 60))]
        )
        #expect(insets.leading == 0)
        #expect(insets.trailing == 60)
    }

    @Test func regionsOutsideTheViewDoNotChangeTheLayout() {
        let insets = ReservedRegionLayout.insets(
            size: size,
            avoiding: [region(CGRect(x: 900, y: 0, width: 40, height: 600))]
        )
        #expect(insets.trailing == 0)
    }

    @Test func consecutiveRegionsAreAppliedCumulatively() {
        let insets = ReservedRegionLayout.insets(
            size: size,
            avoiding: [
                region(CGRect(x: 300, y: 0, width: 40, height: 600)),
                region(CGRect(x: 340, y: 400, width: 460, height: 20))
            ]
        )
        #expect(insets.leading == 340)
        #expect(insets.trailing == 0)
        #expect(insets.bottom == 200)
    }
}
