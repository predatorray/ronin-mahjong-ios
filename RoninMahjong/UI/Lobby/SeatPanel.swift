import MahjongEngine
import SwiftUI

/// Who sits here? A friend who still has to come, a bot or an AI agent. For the host.
struct SeatPanel: View {
    @Bindable var model: AppModel
    var index: Int
    @State private var avatar: String?
    @State private var level = BotLevel.normal
    @Environment(\.metrics) private var m
    @Environment(\.localizer) private var t

    private var player: PlayerState? { model.snapshot?.lobby?.seats[index] ?? nil }

    var body: some View {
        PanelView(title: t("lobby.seatTitle", ["wind": t.wind(index)]) + " · " + t("lobby.who"), width: 560, close: { model.panel = nil }) {
            VStack(spacing: m(12)) {
                if let player, player.kind == .human {
                    HStack(spacing: m(12)) {
                        Portrait(character: .find(player.avatar), face: .happy, size: m(56))
                        Text(player.name).font(.cute(m(18), .heavy))
                        Spacer()
                        CandyButton(title: t("lobby.removePlayer"), symbol: "person.fill.xmark", candy: .cherry, size: 14) { keepOpen() }
                    }
                } else {
                    if model.snapshot?.mode == .online {
                        if player == nil {
                            FormRow(title: t("lobby.invite")) {
                                CandyButton(title: t("lobby.showQR"), symbol: "qrcode", candy: .mint, size: 14) { model.panel = .invite }
                            }
                        } else {
                            FormRow(title: t("lobby.friend"), help: t("lobby.friendText")) {
                                CandyButton(title: t("lobby.openSeat"), symbol: "person.badge.plus", candy: .mint, size: 14) { keepOpen() }
                            }
                        }
                    }
                    HStack(spacing: m(8)) {
                        ForEach(Character.all) { c in
                            let on = c.id == avatar
                            Button { avatar = c.id } label: {
                                VStack(spacing: m(3)) {
                                    Portrait(character: c, face: on ? .happy : .neutral, size: m(50), ring: on ? .rose : .white)
                                    Text(c.name(t.language)).font(.cute(m(11), on ? .black : .semibold)).foregroundStyle(on ? Color.rose : Color.plum)
                                        .lineLimit(1).minimumScaleFactor(0.7)
                                }
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(on ? .isSelected : [])
                        }
                    }
                    HStack(spacing: m(12)) {
                        ChoiceBar(options: BotLevel.allCases.map { ($0, t("level.\($0.rawValue)")) }, selection: $level)
                        CandyButton(title: t("lobby.bot"), symbol: "checkmark", candy: .grape, size: 16, wide: true) {
                            model.engine.send(.setBot(index: index, avatar: avatar, level: level))
                            model.panel = nil
                        }
                    }
                    agent
                }
            }
            .padding(m(16))
        }
        .task {
            // the player may turn on Apple Intelligence and come back to this panel
            while !Task.isCancelled {
                model.agents.refresh()
                try? await Task.sleep(for: .seconds(2))
            }
        }
        .onAppear {
            level = player?.botLevel ?? model.settings.botLevel
            let used = Set((model.snapshot?.lobby?.seats ?? []).compactMap { $0?.avatar })
            avatar = player?.avatar ?? Character.all.first { !used.contains($0.id) }?.id
        }
    }

    /// Left out where the device cannot run Apple's language model.
    @ViewBuilder
    private var agent: some View {
        switch model.agents.status {
        case .unsupported: EmptyView()
        case .turnedOff: FormRow(title: t("lobby.ai"), help: t("lobby.aiTurnedOff")) { EmptyView() }
        case .preparing: FormRow(title: t("lobby.ai"), help: t("lobby.aiPreparing")) { ProgressView().tint(.rose) }
        case .ready:
            FormRow(title: "Apple Intelligence", help: t("lobby.aiHelp")) {
                CandyButton(title: t("lobby.ai"), symbol: "sparkles", candy: .grape, size: 14) {
                    model.engine.send(.setAgent(index: index, avatar: avatar))
                    model.panel = nil
                }
            }
        }
    }

    private func keepOpen() {
        model.engine.send(.openSeat(index: index))
        model.panel = nil
    }
}
