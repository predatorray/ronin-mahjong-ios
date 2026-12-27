import MahjongEngine
import SwiftUI
import UIKit

/// The room before the game: who sits where, the invitation, and the rules.
struct LobbyView: View {
    @Bindable var model: AppModel
    var snapshot: Snapshot
    @Environment(\.metrics) private var m
    @Environment(\.localizer) private var t

    private var online: Bool { snapshot.mode == .online }
    private var seats: [PlayerState?] { snapshot.lobby?.seats ?? [] }
    private var openSeats: Int { seats.filter { $0 == nil }.count }

    var body: some View {
        ZStack {
            Scenery(character: model.character, focus: 0.35)
            VStack(spacing: m(10)) {
                header
                HStack(alignment: .top, spacing: m(14)) {
                    HStack(spacing: m(10)) {
                        ForEach(seats.indices, id: \.self) { i in
                            SeatCard(
                                wind: i, player: seats[i], editable: snapshot.isHost && !(seats[i]?.isMe ?? false),
                                room: i == seats.firstIndex { $0 == nil } ? snapshot.room : nil,
                                edit: { model.panel = .seat(i) }, invite: { model.panel = .invite })
                        }
                    }
                    .frame(maxWidth: .infinity)
                    side
                        .frame(width: m(252))
                }
                .frame(maxHeight: m(m.roomy ? 400 : 330))
            }
            .padding(.top, max(m(12), m.safe.top))
            .padding(.bottom, max(m(12), m.safe.bottom))
            .padding(.horizontal, m.sideInset)
            if case .unavailable(let reason) = snapshot.problem {
                ConnectionNotice(title: t("error.network"), text: reason, atTop: false, retry: model.reconnect)
            }
        }
        .frame(width: m.size.width, height: m.size.height)
    }

    private var header: some View {
        HStack(spacing: m(10)) {
            RoundButton(symbol: "chevron.left", label: t("lobby.leave"), size: 36) {
                if online && snapshot.isHost && snapshot.connected > 1 { model.panel = .leaveLobby } else { model.leave() }
            }
            if online {
                Invitation(room: snapshot.room ?? "").fixedSize().layoutPriority(1)
                if openSeats > 0 {
                    RoundButton(symbol: "qrcode", label: t("lobby.showQR"), candy: .mint, size: 36) { model.panel = .invite }
                }
                Pill(text: t("lobby.connected", ["n": snapshot.connected]), symbol: "person.2.fill", color: Color.plum.opacity(0.7), size: 12)
            } else {
                Text(t("lobby.newGame"))
                    .font(.cute(m(22), .black))
                    .foregroundStyle(model.character.accentColor)
                    .shadow(color: .white, radius: 0, y: m(2))
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            if snapshot.isHost {
                // left out where the invitation needs the space
                ViewThatFits(in: .horizontal) {
                    Text(t("lobby.tapSeat"))
                        .font(.cute(m(12)))
                        .foregroundStyle(Color.plum)
                        .lineLimit(1)
                        .padding(.horizontal, m(12))
                        .padding(.vertical, m(4))
                        .background(Capsule().fill(.white.opacity(0.75)))
                    Color.clear.frame(width: 0, height: 0)
                }
            }
        }
    }

    private var side: some View {
        VStack(spacing: m(9)) {
            if snapshot.isHost {
                VStack(spacing: m(6)) {
                    setting("lobby.length") {
                        ChoiceBar(options: [(.east, t("lobby.east")), (.hanchan, t("lobby.hanchan"))], selection: rule(\.length), wide: true)
                    }
                    setting("lobby.difficulty") {
                        ChoiceBar(options: BotLevel.allCases.map { ($0, t("level.\($0.rawValue)")) }, selection: botLevel, wide: true)
                    }
                    Button { model.panel = .rules } label: {
                        HStack {
                            Image(systemName: "list.bullet.rectangle.fill")
                            Text(t("lobby.rules"))
                            Spacer()
                            Text(t(snapshot.rules.isStandard ? "lobby.rulesStandard" : "lobby.rulesCustom")).foregroundStyle(Color.plumSoft)
                            Image(systemName: "chevron.right").foregroundStyle(Color.plumSoft)
                        }
                        .font(.cute(m(13)))
                        .foregroundStyle(Color.plum)
                        .padding(.horizontal, m(12))
                        .frame(height: m(34))
                        .background(Capsule().fill(Color.blush))
                    }
                    .buttonStyle(.plain)
                }
                .padding(m(10))
                .background(card)
                Spacer(minLength: 0)
                if openSeats > 0 {
                    CandyButton(title: t("lobby.fillBots"), symbol: "wand.and.stars", candy: .grape, size: 14, wide: true) {
                        model.engine.send(.fillBots(model.settings.botLevel))
                    }
                }
                CandyButton(title: t("lobby.start"), symbol: "play.fill", size: 20, wide: true) { model.engine.send(.start) }
                    .disabled(snapshot.lobby?.canStart != true)
            } else {
                VStack(spacing: m(6)) {
                    fact("lobby.length", t(snapshot.rules.length == .east ? "lobby.east" : "lobby.hanchan"))
                    fact("lobby.turnTimer", snapshot.rules.turnSeconds == 0 ? t("lobby.unlimited") : t("lobby.seconds", ["s": snapshot.rules.turnSeconds]))
                    fact("lobby.rules", t(snapshot.rules.isStandard ? "lobby.rulesStandard" : "lobby.rulesCustom"))
                }
                .padding(m(12))
                .background(card)
                Spacer(minLength: 0)
                HStack(spacing: m(8)) {
                    ProgressView().tint(.rose)
                    Text(t(seats.contains { $0?.isMe ?? false } ? "lobby.waitingHost" : "lobby.notSeated"))
                        .font(.cute(m(13), .heavy))
                        .foregroundStyle(Color.plum)
                        .multilineTextAlignment(.leading)
                }
                .padding(m(12))
                .frame(maxWidth: .infinity)
                .background(card)
            }
        }
    }

    private var card: some View {
        RoundedRectangle(cornerRadius: m(18), style: .continuous).fill(Color.cream.opacity(0.94))
            .shadow(color: Color.plum.opacity(0.18), radius: m(6), y: m(3))
    }

    private func setting<Control: View>(_ key: String, @ViewBuilder control: () -> Control) -> some View {
        VStack(alignment: .leading, spacing: m(2)) {
            Text(t(key)).font(.cute(m(11))).foregroundStyle(Color.plumSoft)
            control()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func fact(_ key: String, _ value: String) -> some View {
        HStack {
            Text(t(key)).foregroundStyle(Color.plumSoft)
            Spacer()
            Text(value)
        }
        .font(.cute(m(13)))
        .foregroundStyle(Color.plum)
    }

    /// Changing a rule changes it in the room and for the next one.
    private func rule<Value>(_ path: WritableKeyPath<RuleConfig, Value>) -> Binding<Value> {
        Binding(get: { snapshot.rules[keyPath: path] }, set: { value in
            var rules = snapshot.rules
            rules[keyPath: path] = value
            model.setRules(rules)
        })
    }

    private var botLevel: Binding<BotLevel> {
        Binding(get: { model.settings.botLevel }, set: { level in
            model.settings.botLevel = level
            model.engine.send(.setBotLevel(level))
        })
    }
}

/// A seat at the table with the character who sits there.
private struct SeatCard: View {
    var wind: Int
    var player: PlayerState?
    var editable: Bool
    /// The room that this open seat invites to.
    var room: String?
    var edit: () -> Void
    var invite: () -> Void
    @Environment(\.metrics) private var m
    @Environment(\.localizer) private var t

    var body: some View {
        ZStack {
            seat
            if player == nil { open }
        }
    }

    private var seat: some View {
        Button(action: edit) {
            ZStack(alignment: .bottom) {
                if let player { taken(player) } else { Color.cream.opacity(0.8) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: m(20), style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: m(20), style: .continuous).strokeBorder(player?.isMe == true ? Color.gold : .white, lineWidth: m(3)))
            .overlay(alignment: .topLeading) {
                Text(t.windLetter(wind))
                    .font(.cute(m(15), .black))
                    .foregroundStyle(wind == 0 ? .white : Color.plum)
                    .frame(width: m(27), height: m(27))
                    .background(Circle().fill(wind == 0 ? Color.rose : .white))
                    .shadow(color: .black.opacity(0.2), radius: m(2), y: 1)
                    .padding(m(8))
            }
            .shadow(color: Color.plum.opacity(0.25), radius: m(6), y: m(4))
        }
        .buttonStyle(.plain)
        // not .disabled, which would fade the character
        .allowsHitTesting(editable)
        .accessibilityLabel(t("lobby.seatTitle", ["wind": t.wind(wind)]) + " " + (player?.name ?? t("lobby.openSeat")))
    }

    private func taken(_ player: PlayerState) -> some View {
        let c = Character.find(player.avatar)
        return ZStack(alignment: .bottom) {
            LinearGradient(colors: [c.lightColor, c.deepColor], startPoint: .top, endPoint: .bottom)
            GeometryReader { g in
                Bust(character: c, height: max(g.size.height * 0.98, g.size.width * 1.5))
                    .frame(width: g.size.width, height: g.size.height, alignment: .top)
                    .clipped()
            }
            VStack(spacing: m(3)) {
                Text(player.name)
                    .font(.cute(m(15), .black))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .shadow(color: .black.opacity(0.45), radius: m(2), y: 1)
                switch player.kind {
                case .human: Pill(text: t(player.isMe ? "lobby.you" : "lobby.friend"), symbol: player.isMe ? "heart.fill" : "person.fill", color: player.isMe ? .rose : .jade)
                case .bot: Pill(text: t("lobby.bot") + " · " + t("level.\((player.botLevel ?? .normal).rawValue)"), color: Color.plum.opacity(0.75))
                case .ai: Pill(text: t("lobby.ai"), symbol: "sparkles", color: Color(hex: 0x8a58e0))
                }
            }
            .padding(.horizontal, m(6))
            .padding(.top, m(30))
            .padding(.bottom, m(10))
            .frame(maxWidth: .infinity)
            .background(LinearGradient(colors: [c.accentColor.opacity(0), c.accentColor.opacity(0.88)], startPoint: .top, endPoint: .bottom))
        }
    }

    /// Lies on the button of the seat, because the QR code is a button of its own: it opens a larger one.
    private var open: some View {
        VStack(spacing: m(8)) {
            if let room {
                Button(action: invite) {
                    VStack(spacing: m(8)) {
                        QRCode(text: Invite.link(room).absoluteString)
                            .frame(maxWidth: m(132))
                            .clipShape(RoundedRectangle(cornerRadius: m(8), style: .continuous))
                        HStack(spacing: m(4)) {
                            Image(systemName: "arrow.up.left.and.arrow.down.right")
                            Text(t("lobby.scan"))
                        }
                        .font(.cute(m(11), .semibold))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(t("lobby.showQR"))
            } else {
                Image(systemName: "person.crop.circle.dashed").font(.system(size: m(40), weight: .semibold)).allowsHitTesting(false)
            }
            Text(t("lobby.waitingPlayer")).font(.cute(m(12), .heavy)).multilineTextAlignment(.center).allowsHitTesting(false)
        }
        .foregroundStyle(Color.plumSoft)
        .padding(m(8))
    }
}

/// The room code with the ways to pass it on.
private struct Invitation: View {
    var room: String
    @State private var copied = false
    @Environment(\.metrics) private var m
    @Environment(\.localizer) private var t

    var body: some View {
        HStack(spacing: m(8)) {
            Button {
                UIPasteboard.general.string = room.uppercased()
                copied = true
            } label: {
                HStack(spacing: m(7)) {
                    Text(copied ? t("lobby.copied") : t("lobby.room", ["code": room.uppercased()]))
                        .font(.cute(m(17), .black))
                        .lineLimit(1)
                    Image(systemName: copied ? "checkmark" : "doc.on.doc").font(.system(size: m(12), weight: .bold))
                }
                .foregroundStyle(Color.rose)
                .padding(.horizontal, m(15))
                .frame(height: m(36))
            }
            .buttonStyle(CandyButtonStyle(candy: .milk, radius: m(18), depth: m(3)))
            .accessibilityLabel(t("lobby.copyCode"))
            ShareButton(room: room)
        }
        .task(id: copied) {
            guard copied else { return }
            try? await Task.sleep(for: .seconds(1.6))
            copied = false
        }
    }
}
