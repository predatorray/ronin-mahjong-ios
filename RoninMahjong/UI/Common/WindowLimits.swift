#if targetEnvironment(macCatalyst)
import SwiftUI
import UIKit

/// Keeps the Mac window from getting too small for the screens.
struct WindowLimits: UIViewRepresentable {
    func makeUIView(context: Context) -> LimitsView { LimitsView() }
    func updateUIView(_ view: LimitsView, context: Context) {}

    final class LimitsView: UIView {
        override func didMoveToWindow() {
            super.didMoveToWindow()
            // a typical iPhone and the title bar
            window?.windowScene?.sizeRestrictions?.minimumSize = CGSize(width: 844, height: 430)
        }
    }
}
#endif
