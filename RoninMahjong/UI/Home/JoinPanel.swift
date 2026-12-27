import MahjongEngine
import SwiftUI
import UIKit

/// Choose a room nearby, enter the code of one, paste an invitation, or go on to scan a QR code.
struct JoinPanel: View {
    @Bindable var model: AppModel
    @State private var text = ""
    @State private var search = LocalRoomNetwork.Search.found([])
    @FocusState private var typing: Bool
    @Environment(\.metrics) private var m
    @Environment(\.localizer) private var t

    private var code: String { Invite.code(in: text) }

    var body: some View {
        PanelView(title: t("home.joinRoom"), width: 640, atTop: true, close: { model.panel = nil }) {
            HStack(alignment: .top, spacing: m(16)) {
                nearby
                form.frame(width: m(272))
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(m(16))
        }
        // only while the panel is open, because it can slow down the Wi-Fi
        .task { for await result in LocalRoomNetwork.rooms() { search = result } }
    }

    // MARK: Nearby

    private var nearby: some View {
        VStack(spacing: m(8)) {
            HStack(spacing: m(8)) {
                Text(t("home.nearby")).font(.cute(m(14), .heavy))
                Spacer()
                ProgressView().tint(.rose)
            }
            switch search {
            case .found(let rooms) where !rooms.isEmpty:
                ScrollView {
                    VStack(spacing: m(8)) { ForEach(rooms) { row($0) } }
                }
                // as high as the form next to it, however many rooms there are
                .frame(idealHeight: m(120), maxHeight: .infinity)
            case .found: notice(t("home.nearbyHelp"))
            case .failed(.accessDenied): notice(t("error.accessDenied"), settings: true)
            case .failed(let problem): notice(problem.networkText(t) ?? t("error.network"))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func row(_ room: NearbyRoom) -> some View {
        let isFull = room.notice.freeSeats == 0
        return Button { model.join(room.code) } label: {
            HStack(spacing: m(10)) {
                Portrait(character: .find(room.notice.avatar), face: .happy, size: m(34))
                Text(room.notice.host).font(.cute(m(15), .heavy)).lineLimit(1)
                Spacer(minLength: 0)
                Pill(
                    text: isFull ? t("home.roomFull") : t("home.freeSeats", ["n": room.notice.freeSeats]),
                    color: isFull ? Color(hex: 0xb7a3af) : .jade)
            }
            .padding(.horizontal, m(12))
            .frame(height: m(48))
        }
        .buttonStyle(CandyButtonStyle(candy: .milk, radius: m(18), depth: m(3)))
        .disabled(isFull)
    }

    private func notice(_ text: String, settings: Bool = false) -> some View {
        VStack(spacing: m(10)) {
            Image(systemName: "wifi").font(.system(size: m(30), weight: .semibold))
            Text(text)
                .font(.cute(m(12), .semibold))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if settings {
                CandyButton(title: t("home.openSettings"), symbol: "gearshape.fill", candy: .sky, size: 13) {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
            }
        }
        .foregroundStyle(Color.plumSoft)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: By code

    /// What is needed for typing comes first, because the keyboard covers the rest.
    private var form: some View {
        VStack(spacing: m(10)) {
            HStack(spacing: m(8)) {
                CuteField(prompt: t("home.roomCode"), text: $text, keyboard: .asciiCapable)
                    .focused($typing)
                    .onSubmit(join)
                CandyButton(title: t("home.paste"), symbol: "doc.on.clipboard", candy: .milk, size: 13) {
                    if let pasted = UIPasteboard.general.string { text = Invite.code(in: pasted).uppercased() }
                }
            }
            CandyButton(title: t("home.join"), symbol: "arrow.right.circle.fill", candy: .sky, size: 17, wide: true, action: join)
                .disabled(!Invite.isComplete(code))
            Text(t("home.joinHelp"))
                .font(.cute(m(11), .semibold))
                .foregroundStyle(Color.plumSoft)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            CandyButton(title: t("home.scan"), symbol: "qrcode.viewfinder", candy: .mint, size: 15, wide: true) {
                typing = false
                model.panel = .scan
            }
        }
    }

    private func join() {
        guard Invite.isComplete(code) else { return }
        typing = false
        model.join(code)
    }
}
