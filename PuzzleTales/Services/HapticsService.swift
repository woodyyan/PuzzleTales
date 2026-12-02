import UIKit

final class HapticsService {
    private let lightGenerator = UIImpactFeedbackGenerator(style: .light)
    private let mediumGenerator = UIImpactFeedbackGenerator(style: .medium)
    private let rigidGenerator = UIImpactFeedbackGenerator(style: .rigid)
    private let notificationGenerator = UINotificationFeedbackGenerator()

    /// Lifting a block.
    func playPickup(enabled: Bool) {
        guard enabled else { return }
        lightGenerator.prepare()
        lightGenerator.impactOccurred(intensity: 0.35)
    }

    /// Two pieces merging; the tap gets stronger as the combo grows.
    func playMerge(combo: Int, enabled: Bool) {
        guard enabled else { return }
        mediumGenerator.prepare()
        let intensity = min(1.0, 0.55 + 0.12 * Double(max(combo, 1) - 1))
        mediumGenerator.impactOccurred(intensity: intensity)
    }

    /// Drag rejected because it would leave the board.
    func playBounce(enabled: Bool) {
        guard enabled else { return }
        rigidGenerator.prepare()
        rigidGenerator.impactOccurred(intensity: 0.45)
    }

    func playCompletion(enabled: Bool) {
        guard enabled else { return }
        notificationGenerator.prepare()
        notificationGenerator.notificationOccurred(.success)
    }
}
