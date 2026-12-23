import SwiftUI

/// The mahjong table.
struct TableView: View {
    @Bindable var model: AppModel
    var snapshot: Snapshot
    var table: TableState

    @State private var riichi = false
    @State private var lifted: Int?
    @Environment(\.metrics) private var m
    @Environment(\.localizer) private var t

    private var style: AppSettings.TileStyle { model.settings.tileStyle }
    private var gold: Set<Int> { Set(table.doraKinds) }

    var body: some View {
        let layout = TableLayout(m, melds: table.seats[0].melds, right: table.seats[1].melds)
        ZStack(alignment: .topLeading) {
            backdrop
            TableMatView(camera: layout.camera)
                .frame(width: m.size.width, height: m.size.height)
            center(layout.camera)
            TableLayersView(scene: TableScene(table), camera: layout.camera, style: style)
                .frame(width: m.size.width, height: m.size.height)
            plates(layout)
            corners
            if !table.spectating {
                OwnHand(
                    seat: table.seats[0], prompt: table.prompt, goldKinds: gold, layout: layout, settings: model.settings,
                    riichi: riichi, lifted: $lifted
                ) { index in
                    model.act(.discard(index: index, riichi: riichi))
                }
            }
            aboveHand(layout)
            calls(layout)
            overlays
        }
        .frame(width: m.size.width, height: m.size.height)
        .onChange(of: table.prompt?.id) {
            riichi = false
            lifted = nil
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: snapshot.calls)
    }

    private var backdrop: some View {
        RadialGradient(
            colors: [Color(hex: 0xf7b7cf), Color(hex: 0xb8608f), Color(hex: 0x5a2a58)], center: .center,
            startRadius: m.size.height * 0.3, endRadius: m.size.width * 0.62)
    }

    private func center(_ camera: TableCamera) -> some View {
        let half = TableScene.panel
        let step = half * 2 / CenterPanel.side
        return CenterPanel(table: table)
            .projectionEffect(ProjectionTransform(camera.transform(origin: TableScene.panelCenter + Vector(-half, half), right: Vector(step, 0), down: Vector(0, -step))))
    }

    // MARK: - Players

    private func plates(_ layout: TableLayout) -> some View {
        ForEach(0..<4) { p in
            PlayerPlate(seat: table.seats[p], mood: mood(p), size: m(p == 0 ? 46 : 42)) { model.panel = .offline(p) }
                .position(layout.plate(p, m))
        }
    }

    private func mood(_ p: Int) -> Character.Face {
        if let call = snapshot.calls.last(where: { $0.seat == p }) { return call.line == .riichi ? .smug : .happy }
        if let result = table.result { return result.deltas[p] > 0 ? .happy : result.deltas[p] < 0 ? .sad : .neutral }
        return .neutral
    }

    private func calls(_ layout: TableLayout) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(snapshot.calls) { call in
                let character = Character.find(table.seats[call.seat].player.avatar)
                switch call.line {
                case .riichi, .ron, .tsumo:
                    CutIn(character: character, line: Character.Line(rawValue: call.line.rawValue)!, fromLeft: call.seat != 1)
                default:
                    let at = layout.plate(call.seat, m)
                    CallBubble(text: t("action.\(call.line.rawValue)"), color: character.accentColor)
                        .position(x: at.x + m(call.seat == 1 ? -76 : 76), y: at.y - m(call.seat == 2 ? 0 : 16))
                }
            }
        }
        .allowsHitTesting(false)
    }

    // MARK: - Around the table

    private var corners: some View {
        VStack {
            HStack(alignment: .top) {
                info
                Spacer()
                RoundButton(symbol: "line.3.horizontal", label: t("table.menu"), size: 36) { model.panel = .menu }
            }
            Spacer()
        }
        .padding(.top, max(m(8), m.safe.top))
        .padding(.horizontal, m.sideInset)
        .frame(width: m.size.width, height: m.size.height)
    }

    private var info: some View {
        VStack(alignment: .leading, spacing: m(4)) {
            HStack(spacing: m(5)) {
                Text(t("table.dora")).font(.cute(m(11), .heavy)).foregroundStyle(Color(hex: 0xffe3a1))
                HStack(spacing: m(1)) {
                    ForEach(0..<5) { i in
                        if i < table.doraIndicators.count {
                            TileFace(id: table.doraIndicators[i], width: m(19), style: style)
                        } else {
                            TileBack(width: m(19)).opacity(0.8)
                        }
                    }
                }
            }
            HStack(spacing: m(10)) {
                counter("table_stick", table.riichiSticks)
                counter("table_honba", table.honba)
            }
        }
        .padding(.horizontal, m(9))
        .padding(.vertical, m(6))
        .background(RoundedRectangle(cornerRadius: m(13), style: .continuous).fill(Color.plum.opacity(0.78)))
        .overlay(RoundedRectangle(cornerRadius: m(13), style: .continuous).strokeBorder(.white.opacity(0.25), lineWidth: 1))
    }

    private func counter(_ stick: String, _ n: Int) -> some View {
        HStack(spacing: m(4)) {
            Art.image(stick).resizable().frame(width: m(34), height: m(4.5))
            Text("×\(n)").font(.cute(m(11), .heavy)).foregroundStyle(.white)
        }
    }

    // MARK: - Above the hand

    /// Between the player's portrait and the right edge: play aids, waits, and what can be done now.
    private func aboveHand(_ layout: TableLayout) -> some View {
        VStack(alignment: .trailing, spacing: m(6)) {
            Spacer()
            if let hint {
                Text(hint)
                    .font(.cute(m(13), .heavy))
                    .foregroundStyle(.white)
                    .padding(.horizontal, m(12))
                    .padding(.vertical, m(4))
                    .background(Capsule().fill(Color.plum.opacity(0.8)))
            }
            HStack(alignment: .bottom, spacing: m(8)) {
                if !table.spectating {
                    aids
                    if !waits.isEmpty { WaitList(waits: waits, furiten: lifted == nil && table.furiten, style: style) }
                }
                Spacer(minLength: m(8))
                if let prompt = table.prompt {
                    ActionBar(prompt: prompt, goldKinds: gold, style: style, riichi: $riichi, act: model.act)
                    Countdown(prompt: prompt)
                }
            }
        }
        .padding(.leading, m.sideInset + m(66))
        .padding(.trailing, m.sideInset)
        .frame(width: m.size.width, height: layout.handTop - m(lifted == nil ? 9 : 14), alignment: .bottom)
    }

    private var hint: String? {
        guard let prompt = table.prompt, prompt.kind == .turn else { return nil }
        if riichi { return t("action.hintRiichi") }
        if let lifted, prompt.discards.contains(lifted), !model.settings.quickDiscard { return t("table.tapAgain") }
        return nil
    }

    /// Of the hand after discarding the lifted tile, or of the hand as it is.
    private var waits: [Wait] {
        if let lifted, let after = table.prompt?.waitsAfter[String(lifted)] { return after }
        return table.waits
    }

    private var aids: some View {
        VStack(alignment: .leading, spacing: m(4)) {
            aid("table.autoWin", $model.autoWin)
            aid("table.noCalls", $model.noCalls)
        }
    }

    private func aid(_ key: String, _ on: Binding<Bool>) -> some View {
        Button { on.wrappedValue.toggle() } label: {
            Pill(
                text: t(key), symbol: on.wrappedValue ? "checkmark.circle.fill" : "circle",
                color: on.wrappedValue ? Color.rose : Color.plum.opacity(0.7), size: 10)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on.wrappedValue ? .isSelected : [])
    }

    // MARK: - Over the table

    @ViewBuilder
    private var overlays: some View {
        if let n = table.shuffled {
            notice { Text(t("table.shuffling", ["n": n])) }
        } else if table.step == "deal" {
            notice { Text(t("table.gettingReady")) }
        }
        if let final = table.final, table.result == nil || !showResult {
            FinalView(model: model, table: table, standings: final)
        } else if let result = table.result, snapshot.calls.isEmpty {
            ResultView(model: model, table: table, result: result, last: table.final != nil) { seenResult = table.hand }
        }
        if !snapshot.linked, table.final == nil {
            lost
        }
    }

    /// The result of the last hand stays until the player moves on to the standings.
    @State private var seenResult: Int?
    private var showResult: Bool { seenResult != table.hand }

    private func notice<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        HStack(spacing: m(10)) {
            ProgressView().tint(.white)
            content()
        }
        .font(.cute(m(16), .heavy))
        .foregroundStyle(.white)
        .padding(.horizontal, m(20))
        .padding(.vertical, m(12))
        .background(Capsule().fill(Color.plum.opacity(0.88)))
        .frame(width: m.size.width, height: m.size.height)
    }

    private var lost: some View {
        VStack {
            HStack(spacing: m(12)) {
                Image(systemName: "wifi.exclamationmark").font(.system(size: m(20), weight: .bold))
                VStack(alignment: .leading, spacing: 0) {
                    Text(t("table.lost")).font(.cute(m(15), .heavy))
                    Text(t("table.lostText")).font(.cute(m(12), .semibold))
                }
                CandyButton(title: t("table.reconnect"), candy: .honey, size: 13) { model.reconnect() }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, m(18))
            .padding(.vertical, m(8))
            .background(Capsule().fill(Color(hex: 0xb23a52)))
            .padding(.top, max(m(10), m.safe.top))
            Spacer()
        }
        .frame(width: m.size.width, height: m.size.height)
    }
}
