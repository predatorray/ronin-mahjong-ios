import SwiftUI
import UIKit

/// Enter the code of a room, paste an invitation, or go on to scan a QR code.
struct JoinPanel: View {
    @Bindable var model: AppModel
    @State private var text = ""
    @FocusState private var typing: Bool
    @Environment(\.metrics) private var m
    @Environment(\.localizer) private var t

    private var code: String { Invite.code(in: text) }

    var body: some View {
        PanelView(title: t("home.joinRoom"), width: 560, atTop: true, close: { model.panel = nil }) {
            HStack(spacing: m(14)) {
                form
                scan
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(m(16))
        }
        .onAppear { typing = true }
    }

    private var form: some View {
        VStack(spacing: m(12)) {
            Text(t("home.joinHelp"))
                .font(.cute(m(12), .semibold))
                .foregroundStyle(Color.plumSoft)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: m(8)) {
                CuteField(prompt: t("home.roomCode"), text: $text, keyboard: .asciiCapable)
                    .focused($typing)
                    .onSubmit(join)
                CandyButton(title: t("home.paste"), symbol: "doc.on.clipboard", candy: .milk, size: 14) {
                    if let pasted = UIPasteboard.general.string { text = Invite.code(in: pasted).uppercased() }
                }
            }
            CandyButton(title: t("home.join"), symbol: "arrow.right.circle.fill", candy: .sky, size: 18, wide: true, action: join)
                .disabled(code.count < Invite.shortest)
        }
    }

    /// Next to the form and as high as it is, because the keyboard covers what is below.
    private var scan: some View {
        Button {
            typing = false
            model.panel = .scan
        } label: {
            VStack(spacing: m(8)) {
                Image(systemName: "qrcode.viewfinder").font(.system(size: m(46), weight: .semibold))
                Text(t("home.scan"))
                    .font(.cute(m(14), .heavy))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
            }
            .shadow(color: Candy.mint.lip.opacity(0.7), radius: 0, y: 1)
            .padding(m(8))
            .frame(width: m(118))
            .frame(maxHeight: .infinity)
        }
        .buttonStyle(CandyButtonStyle(candy: .mint, radius: m(20), depth: m(4)))
    }

    private func join() {
        guard code.count >= Invite.shortest else { return }
        typing = false
        model.join(code)
    }
}
