import SwiftUI

/// The size of the window and everything that follows from it. The app is always in landscape, from
/// an iPhone SE (667 x 375) to a 13-inch iPad (1376 x 1032), so screens are laid out once and scaled.
/// On a Mac the window can be larger still.
struct Metrics: Equatable {
    var size = CGSize(width: 874, height: 402)
    var safe = EdgeInsets(top: 0, leading: 62, bottom: 21, trailing: 62)

    /// 1 on a typical iPhone.
    var scale: CGFloat {
        min(max(min(size.height / 390, size.width / 844), 0.86), 3)
    }

    /// Taller than a phone for its width: an iPad, or a Mac window of that shape.
    var roomy: Bool { size.height > 500 * scale }

    /// A length in points at the scale of this screen.
    func callAsFunction(_ length: CGFloat) -> CGFloat { length * scale }

    /// Distance to keep from the left and right edges: rounded corners and the camera are there.
    var sideInset: CGFloat { max(safe.leading, safe.trailing, 14 * scale) }

    /// The largest part of a window with a shape the screens are made for: between an iPad (4:3)
    /// and an iPhone (about 2.2:1).
    static func fitted(_ window: CGSize) -> CGSize {
        CGSize(width: min(window.width, window.height * 2.2), height: min(window.height, window.width * 0.75))
    }
}

private struct MetricsKey: EnvironmentKey {
    static let defaultValue = Metrics()
}

private struct LocalizerKey: EnvironmentKey {
    static let defaultValue = Localizer(language: .en)
}

extension EnvironmentValues {
    var metrics: Metrics {
        get { self[MetricsKey.self] }
        set { self[MetricsKey.self] = newValue }
    }

    var localizer: Localizer {
        get { self[LocalizerKey.self] }
        set { self[LocalizerKey.self] = newValue }
    }
}
