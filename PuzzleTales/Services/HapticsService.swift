import UIKit

final class HapticsService {
    private let impactGenerator = UIImpactFeedbackGenerator(style: .light)
    private let notificationGenerator = UINotificationFeedbackGenerator()

    func playSnap(enabled: Bool) {
        guard enabled else { return }
        impactGenerator.prepare()
        impactGenerator.impactOccurred(intensity: 0.72)
    }

    func playCompletion(enabled: Bool) {
        guard enabled else { return }
        notificationGenerator.prepare()
        notificationGenerator.notificationOccurred(.success)
    }
}
