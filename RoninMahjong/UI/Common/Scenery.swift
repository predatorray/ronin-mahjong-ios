import SwiftUI
import UIKit

/// The landscape behind the home page and the standings, in the colours of a character.
struct Scenery: View {
    var character: Character
    var petals = true
    /// Where the emblem and its rays are centred, as a share of the width.
    var focus: CGFloat = 0.27
    @State private var turning = false
    @Environment(\.metrics) private var m
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        let w = m.size.width, h = m.size.height
        ZStack {
            LinearGradient(
                stops: [.init(color: character.lightColor, location: 0), .init(color: character.deepColor.opacity(0.75), location: 0.62), .init(color: character.deepColor, location: 1)],
                startPoint: .top, endPoint: .bottom)
                .background(.white)
            Art.image("art_rays").resizable()
                .frame(width: h * 2.3, height: h * 2.3)
                .opacity(0.5)
                .rotationEffect(.degrees(turning ? 360 : 0))
                .animation(still ? nil : .linear(duration: 180).repeatForever(autoreverses: false), value: turning)
                .position(x: w * focus, y: h * 0.45)
            Art.image("art_hills").resizable().scaledToFit()
                .frame(width: max(w, h * 1.9))
                .frame(width: w, height: h * 0.93, alignment: .bottom)
                .frame(height: h, alignment: .top)
            Art.image("art_emblem").resizable()
                .frame(width: h * 1.16, height: h * 1.16)
                .opacity(0.75)
                .rotationEffect(.degrees(turning ? -360 : 0))
                .animation(still ? nil : .linear(duration: 120).repeatForever(autoreverses: false), value: turning)
                .position(x: w * focus, y: h * 0.46)
            Art.image("art_clouds").resizable().scaledToFit()
                .frame(width: max(w, h * 1.7))
                .frame(width: w, height: h, alignment: .bottom)
            Art.image("art_branch").resizable().scaledToFit()
                .frame(width: max(w * 0.5, h * 0.95))
                .frame(width: w, height: h, alignment: .topLeading)
                .offset(x: -h * 0.03, y: -h * 0.05)
            if petals, !still { Petals().frame(width: w, height: h) }
        }
        .frame(width: w, height: h)
        .clipped()
        .onAppear { turning = true }
        .accessibilityHidden(true)
    }
}

/// Falling cherry petals.
struct Petals: UIViewRepresentable {
    func makeUIView(context: Context) -> PetalView { PetalView() }
    func updateUIView(_ view: PetalView, context: Context) {}
}

final class PetalView: UIView {
    override class var layerClass: AnyClass { CAEmitterLayer.self }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        guard let emitter = layer as? CAEmitterLayer else { return }
        emitter.emitterShape = .line
        emitter.emitterCells = ["art_petal1", "art_petal2"].map { name in
            let cell = CAEmitterCell()
            cell.contents = Art.uiImage(name).cgImage
            cell.birthRate = 1.1
            cell.lifetime = 16
            cell.velocity = 34
            cell.velocityRange = 14
            cell.yAcceleration = 3
            cell.xAcceleration = -2.5
            cell.emissionLongitude = .pi
            cell.emissionRange = .pi / 5
            cell.spin = 0.6
            cell.spinRange = 1.6
            cell.scale = 0.15
            cell.scaleRange = 0.07
            cell.alphaSpeed = -0.03
            return cell
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let emitter = layer as? CAEmitterLayer else { return }
        emitter.emitterPosition = CGPoint(x: bounds.midX, y: -20)
        emitter.emitterSize = CGSize(width: bounds.width * 1.2, height: 1)
    }
}

/// What a character says.
struct SpeechBubble: View {
    var text: String
    @Environment(\.metrics) private var m

    var body: some View {
        Text(text)
            .font(.cute(m(14), .heavy))
            .foregroundStyle(Color.plum)
            .multilineTextAlignment(.center)
            .lineLimit(3)
            .padding(.horizontal, m(15))
            .padding(.vertical, m(9))
            .background(RoundedRectangle(cornerRadius: m(18), style: .continuous).fill(.white))
            .overlay(RoundedRectangle(cornerRadius: m(18), style: .continuous).strokeBorder(Color(hex: 0xffb3cc), lineWidth: m(2)))
            .shadow(color: Color.plum.opacity(0.22), radius: m(6), y: m(3))
    }
}
