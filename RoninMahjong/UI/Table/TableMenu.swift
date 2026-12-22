import SwiftUI

/// The menu of the table: go on, settings, leave for now or for good.
struct TableMenu: View {
    @Bindable var model: AppModel
    @Environment(\.metrics) private var m
    @Environment(\.localizer) private var t

    var body: some View {
        let online = model.snapshot?.mode == .online
        PanelView(title: t("table.menu"), width: 420, close: { model.panel = nil }) {
            VStack(spacing: m(10)) {
                if online, let room = model.snapshot?.room {
                    HStack {
                        Text(t("lobby.room", ["code": room.uppercased()])).font(.cute(m(16), .heavy))
                        Spacer()
                        Pill(text: t("lobby.connected", ["n": model.snapshot?.connected ?? 1]), symbol: "person.2.fill", color: .jade, size: 12)
                    }
                    if model.snapshot?.isHost == true {
                        Text(t("lobby.keepOpen"))
                            .font(.cute(m(11.5), .medium))
                            .foregroundStyle(Color.plumSoft)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                CandyButton(title: t("table.resume"), symbol: "play.fill", size: 16, wide: true) { model.panel = nil }
                CandyButton(title: t("common.settings"), symbol: "gearshape.fill", candy: .milk, size: 16, wide: true) { model.panel = .settings }
                HStack(spacing: m(10)) {
                    CandyButton(title: t("table.pause"), symbol: "house.fill", candy: .mint, size: 14, wide: true) { model.pause() }
                    CandyButton(title: t("table.end"), symbol: "flag.fill", candy: .cherry, size: 14, wide: true) { model.panel = .endGame }
                }
                Text(t(online ? "table.pauseOnlineText" : "table.pauseText"))
                    .font(.cute(m(11), .medium))
                    .foregroundStyle(Color.plumSoft)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(m(16))
        }
    }
}
