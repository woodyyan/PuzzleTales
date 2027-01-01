import SwiftUI
import UIKit

extension View {
    /// Gameplay owns horizontal drags. Keep the system back button, but
    /// suspend interactive navigation for this destination only.
    func puzzleBackSwipeDisabled() -> some View {
        background {
            PuzzleBackSwipeGuard()
                .frame(width: 0, height: 0)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

private struct PuzzleBackSwipeGuard: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> Controller {
        Controller()
    }

    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.refreshIfVisible()
    }

    static func dismantleUIViewController(_ controller: Controller, coordinator: ()) {
        controller.deactivate()
    }

    final class Controller: UIViewController {
        private var isActive = false
        private let lock = PuzzleBackSwipeLock()

        override func loadView() {
            let marker = UIView()
            marker.backgroundColor = .clear
            marker.isUserInteractionEnabled = false
            view = marker
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            isActive = true
            // Capture the recognizers once the push has finished, not while
            // UIKit may still be temporarily disabling them for the transition.
            refreshIfVisible()
        }

        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            refreshIfVisible()
        }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            deactivate()
        }

        override func willMove(toParent parent: UIViewController?) {
            if parent == nil { deactivate() }
            super.willMove(toParent: parent)
        }

        func refreshIfVisible() {
            guard isActive, let navigationController,
                  navigationController.viewControllers.count > 1 else { return }

            // iOS 26 recognizes interactive pops both at the screen edge and
            // across the content area. Disable both, not the puzzle's drags.
            lock.disable([
                navigationController.interactivePopGestureRecognizer,
                navigationController.interactiveContentPopGestureRecognizer
            ].compactMap { $0 })
        }

        func deactivate() {
            isActive = false
            lock.restore()
        }
    }
}

/// Remembers the original enabled state exactly once per recognizer. Repeated
/// layout updates must not overwrite it with our own disabled state.
@MainActor
final class PuzzleBackSwipeLock {
    private struct SavedGesture {
        let recognizer: UIGestureRecognizer
        let wasEnabled: Bool
    }

    private var saved: [SavedGesture] = []

    func disable(_ recognizers: [UIGestureRecognizer]) {
        for recognizer in recognizers {
            if !saved.contains(where: { $0.recognizer === recognizer }) {
                saved.append(SavedGesture(recognizer: recognizer, wasEnabled: recognizer.isEnabled))
            }
            if recognizer.isEnabled { recognizer.isEnabled = false }
        }
    }

    func restore() {
        for gesture in saved {
            gesture.recognizer.isEnabled = gesture.wasEnabled
        }
        saved.removeAll()
    }
}
