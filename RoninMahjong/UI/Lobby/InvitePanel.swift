import SwiftUI

/// The QR code of the room, large enough to be scanned from across a table, and the other ways to
/// invite a friend.
struct InvitePanel: View {
    @Bindable var model: AppModel
    @Environment(\.metrics) private var m
    @Environment(\.localizer) private var t

    var body: some View {
        let room = model.snapshot?.room ?? ""
        PanelView(title: t("lobby.invite"), width: 640, height: 370, close: { model.panel = nil }) {
            HStack(spacing: m(18)) {
                QRCode(text: Invite.link(room).absoluteString)
                    .padding(m(14))
                    .background(RoundedRectangle(cornerRadius: m(18), style: .continuous).fill(.white))
                    .aspectRatio(1, contentMode: .fit)
                VStack(spacing: m(12)) {
                    Spacer(minLength: 0)
                    Text(room.uppercased())
                        .font(.cute(m(36), .black))
                        .foregroundStyle(Color.rose)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    Text(t("lobby.inviteHelp"))
                        .font(.cute(m(13), .semibold))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    Pill(text: t("lobby.connected", ["n": model.snapshot?.connected ?? 1]), symbol: "person.2.fill", color: Color.plum.opacity(0.7), size: 12)
                    Spacer(minLength: 0)
                    ShareButton(room: room, wide: true)
                }
                .frame(maxWidth: .infinity)
            }
            .padding(m(16))
        }
    }
}

/// Sends the link to the room with another app. The code is in the message as well, for apps that
/// do not make the link one that can be tapped.
struct ShareButton: View {
    var room: String
    /// Take all the width there is.
    var wide = false
    @Environment(\.metrics) private var m
    @Environment(\.localizer) private var t

    var body: some View {
        let text = t("lobby.shareText", ["code": room.uppercased()])
        ShareLink(
            item: Invite.link(room), message: Text(text),
            preview: SharePreview(text, image: Art.image("logo_\(t.language.rawValue)"))
        ) {
            HStack(spacing: m(6)) {
                Image(systemName: "square.and.arrow.up")
                Text(t("lobby.share")).lineLimit(1)
            }
            .font(.cute(m(15), .heavy))
            .padding(.horizontal, m(16))
            .frame(maxWidth: wide ? .infinity : nil)
            .frame(height: m(36))
        }
        .buttonStyle(CandyButtonStyle(candy: .sky, radius: m(18), depth: m(3)))
    }
}
