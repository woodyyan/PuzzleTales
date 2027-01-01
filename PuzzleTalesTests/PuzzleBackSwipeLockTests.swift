import Testing
import UIKit
@testable import PuzzleTales

@MainActor
struct PuzzleBackSwipeLockTests {
    @Test
    func restoresOriginalGestureStatesAfterRepeatedUpdates() {
        let edge = UIScreenEdgePanGestureRecognizer()
        let content = UIPanGestureRecognizer()
        edge.isEnabled = true
        content.isEnabled = false
        let lock = PuzzleBackSwipeLock()

        lock.disable([edge, content])
        #expect(!edge.isEnabled)
        #expect(!content.isEnabled)

        // Simulate a navigation/layout refresh while gameplay is visible.
        edge.isEnabled = true
        lock.disable([edge, content])
        #expect(!edge.isEnabled)
        #expect(!content.isEnabled)

        lock.restore()
        #expect(edge.isEnabled)
        #expect(!content.isEnabled)

        // Dismantling after disappearing is harmless.
        lock.restore()
        #expect(edge.isEnabled)
        #expect(!content.isEnabled)

        // Re-entering gameplay captures the new original state.
        content.isEnabled = true
        lock.disable([edge, content])
        lock.restore()
        #expect(edge.isEnabled)
        #expect(content.isEnabled)
    }
}
