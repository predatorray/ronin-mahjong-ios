import SwiftUI
import UIKit

/// Enter the code of a room, or paste an invite link.
struct JoinPanel: View {
    @Bindable var model: AppModel
    @State private var text = ""
    @FocusState private var typing: Bool
    @Environment(\.metrics) private var m
    @Environment(\.localizer) private var t

    private var code: String { AppModel.roomCode(in: text) }

    var body: some View {
        PanelView(title: t("home.joinRoom"), width: 440, atTop: true, close: { model.panel = nil }) {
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
                        if let pasted = UIPasteboard.general.string { text = AppModel.roomCode(in: pasted).uppercased() }
                    }
                }
                CandyButton(title: t("home.join"), symbol: "arrow.right.circle.fill", candy: .sky, size: 18, wide: true, action: join)
                    .disabled(code.count < 3)
            }
            .padding(m(16))
        }
        .onAppear { typing = true }
    }

    private func join() {
        guard code.count >= 3 else { return }
        typing = false
        model.panel = nil
        model.begin(.join(code))
    }
}
