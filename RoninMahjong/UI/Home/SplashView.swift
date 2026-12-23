import SwiftUI

/// Shown while the art is decoded and the engine starts. It opens looking exactly like the launch
/// screen of the system, a blossom on pink; then the logo pops up and the blossom becomes a spinner.
struct SplashView: View {
    @Bindable var model: AppModel
    /// Size of LaunchBlossom in points, which the system does not scale with the screen.
    private static let launchSize: CGFloat = 120
    @State private var open = false
    @State private var turning = false
    @Environment(\.metrics) private var m
    @Environment(\.localizer) private var t
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        let w = m.size.width, h = m.size.height
        ZStack {
            Color("LaunchBackground")
            Art.image("art_emblem").resizable()
                .frame(width: h * 1.05, height: h * 1.05)
                .rotationEffect(.degrees(turning ? -40 : 0))
                .animation(still ? nil : .linear(duration: 20), value: turning)
                .opacity(open ? 0.9 : 0)
                .position(x: w / 2, y: h / 2)
            Art.image("logo_\(model.language.rawValue)")
                .resizable()
                .scaledToFit()
                .frame(width: min(m(330), w * 0.5), height: h * 0.46)
                .shadow(color: Color.plum.opacity(0.25), radius: m(6), y: m(4))
                .scaleEffect(open || still ? 1 : 0.5)
                .opacity(open ? 1 : 0)
                .position(x: w / 2, y: h * 0.43)
            Art.image("art_blossom").resizable()
                .frame(width: SplashView.launchSize, height: SplashView.launchSize)
                .rotationEffect(.degrees(turning ? 360 : 0))
                .animation(still ? nil : .linear(duration: 2.4).repeatForever(autoreverses: false), value: turning)
                .scaleEffect(open ? m(46) / SplashView.launchSize : 1)
                .position(x: w / 2, y: open ? h * 0.79 : h / 2)
        }
        .frame(width: w, height: h)
        .accessibilityElement()
        .accessibilityLabel(t("app.name"))
        .onAppear {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) { open = true }
            turning = true
        }
        .task { await model.start() }
    }
}
