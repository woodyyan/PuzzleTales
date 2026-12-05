import SwiftUI

extension View {
    /// Paints the shared icon-coloured backdrop behind the view, including safe areas.
    /// `Color.appBackground` / `Color.appCard` are generated from the asset catalog.
    func appScreenBackground() -> some View {
        background(Color.appBackground.ignoresSafeArea())
    }
}
