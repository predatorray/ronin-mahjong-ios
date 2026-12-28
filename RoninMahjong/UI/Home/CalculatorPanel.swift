import MahjongEngine
import SwiftUI

/// Tells what a winning hand is worth, for a game at a real table: the player taps in the tiles and how
/// the hand was won.
struct CalculatorPanel: View {
    @Bindable var model: AppModel
    @State private var chosen = ScoreSheet.Place.hand
    @State private var showsDetails = false
    @Environment(\.metrics) private var m
    @Environment(\.localizer) private var t

    private var sheet: ScoreSheet { model.sheet }
    private var style: AppSettings.TileStyle { model.settings.tileStyle }

    /// The tiles under the wall only count after riichi.
    private var places: [ScoreSheet.Place] { ScoreSheet.Place.allCases.filter { $0 != .ura || sheet.riichi != .none } }
    private var place: ScoreSheet.Place { places.contains(chosen) ? chosen : .hand }

    /// The art of the keys, to be decoded before the panel opens.
    static func art(_ style: AppSettings.TileStyle) -> [String] {
        (0..<34).map { Tile.art(kind: $0, style: style) } + [4, 13, 22].map { Tile.art(kind: $0, red: true, style: style) }
    }

    var body: some View {
        PanelView(title: t("calc.title"), width: 760, height: 378, close: { model.panel = nil }) {
            if showsDetails, case .win(let value) = sheet.verdict {
                CalculatorDetails(value: value, sheet: sheet, style: style) { showsDetails = false }
            } else {
                HStack(alignment: .top, spacing: 0) {
                    VStack(spacing: m(6)) {
                        SheetHand(model: model, place: place)
                        ChoiceBar(options: places.map { ($0, title($0)) }, selection: Binding(get: { place }, set: { chosen = $0 }), wide: true)
                        TileKeys(model: model, place: place)
                    }
                    .padding(m(10))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    VStack(spacing: 0) {
                        ScrollView {
                            CalculatorOptions(sheet: $model.sheet).padding(m(10))
                        }
                        // there is more below
                        .scrollIndicatorsFlash(onAppear: true)
                        verdict
                    }
                    .frame(width: m(242))
                    .background(Color.blush.opacity(0.7))
                }
            }
        }
        .onChange(of: sheet.rules) { _, rules in model.settings.calculatorRules = rules }
    }

    private func title(_ place: ScoreSheet.Place) -> String {
        switch place {
        case .hand: return t("calc.hand")
        case .chi: return t("action.chi")
        case .pon: return t("action.pon")
        case .kan: return t("action.kan")
        case .ankan: return t("calc.closedKan")
        case .dora: return t("result.dora")
        case .ura: return t("result.uraShort")
        }
    }

    /// The points, or why there are none.
    private var verdict: some View {
        Group {
            switch sheet.verdict {
            case .incomplete(let missing): note(t("calc.missing", ["n": missing]), help: t("calc.hint"))
            case .notWinning: note(t("calc.notWinning"), help: t("calc.hint"))
            case .noYaku: note(t("calc.noYaku"))
            case .win(let value):
                HStack(spacing: m(8)) {
                    VStack(alignment: .leading, spacing: -m(2)) {
                        Text(value.win.limit.map { t("limit.\($0.rawValue)").capitalized } ?? t("result.hanFu", ["han": value.win.han, "fu": value.win.fu]))
                            .font(.cute(m(12), .heavy))
                            .foregroundStyle(value.win.limit == nil ? Color.plum : Color.rose)
                        PointsText(points: value.win.points, size: 27)
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    CandyButton(title: t("calc.details"), symbol: "chevron.right", size: 13, symbolLast: true) {
                        model.feedback.play(.tap, model.settings)
                        showsDetails = true
                    }
                    .fixedSize()
                }
            }
        }
        .padding(.horizontal, m(12))
        .frame(maxWidth: .infinity)
        .frame(height: m(64))
        .background(Color.cream)
    }

    private func note(_ text: String, help: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: m(1)) {
            Text(text).font(.cute(m(14), .heavy)).lineLimit(1).minimumScaleFactor(0.7)
            if let help {
                Text(help).font(.cute(m(10.5), .medium)).foregroundStyle(Color.plumSoft).lineLimit(2).minimumScaleFactor(0.8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The tiles that are on the sheet: the hand with its melds, and the indicators.
private struct SheetHand: View {
    @Bindable var model: AppModel
    var place: ScoreSheet.Place
    @Environment(\.metrics) private var m
    @Environment(\.localizer) private var t

    private var sheet: ScoreSheet { model.sheet }
    private var style: AppSettings.TileStyle { model.settings.tileStyle }

    private var gold: Set<Int> {
        Set((sheet.doraIndicators + (sheet.riichi != .none ? sheet.uraIndicators : [])).map { Tile.dora(after: $0 >> 2) })
    }

    var body: some View {
        VStack(spacing: m(4)) {
            ViewThatFits(in: .horizontal) {
                ForEach([29.0, 27, 25, 23, 21, 19, 17, 15], id: \.self) { row(m($0)) }
            }
            .frame(maxWidth: .infinity)
            .frame(height: m(46))
            HStack(spacing: m(5)) {
                indicators("result.doraIndicators", sheet.doraIndicators, in: .dora)
                if sheet.riichi != .none { indicators("result.uraShort", sheet.uraIndicators, in: .ura).padding(.leading, m(8)) }
                Spacer(minLength: 0)
            }
            .frame(height: m(25))
        }
        .padding(.horizontal, m(8))
        .padding(.vertical, m(4))
        .background(RoundedRectangle(cornerRadius: m(14), style: .continuous).fill(.white))
        .overlay(RoundedRectangle(cornerRadius: m(14), style: .continuous).strokeBorder(Color.blush, lineWidth: 1.5))
    }

    private func row(_ tile: CGFloat) -> some View {
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(sheet.hand, id: \.self) { id in
                Button { model.sheet.win(on: id) } label: { face(id, tile) }
                    .accessibilityHint(t("calc.winOn"))
            }
            if let win = sheet.winningTile {
                face(win, tile)
                    .overlay(RoundedRectangle(cornerRadius: tile * 0.12).strokeBorder(Color.rose, lineWidth: tile * 0.07))
                    .padding(.leading, tile * 0.3)
                    .accessibilityAddTraits(.isSelected)
            }
            ForEach(sheet.melds.indices, id: \.self) { i in
                Menu {
                    if let hasRed = sheet.hasRedFive(meld: i) {
                        Toggle(t("calc.redFive"), isOn: Binding(get: { hasRed }, set: { _ in model.sheet.switchRedFive(meld: i) }))
                    }
                    Button(t("calc.remove"), systemImage: "trash", role: .destructive) { model.sheet.removeMeld(at: i) }
                } label: {
                    MeldRow(meld: sheet.melds[i], goldKinds: gold, style: style, tile: tile * 0.86)
                }
                .padding(.leading, tile * 0.3)
                .accessibilityLabel(sheet.melds[i].tiles.map { Tile.label($0.t) }.joined(separator: " "))
            }
        }
        .buttonStyle(.plain)
    }

    private func face(_ id: Int, _ tile: CGFloat) -> some View {
        TileFace(id: id, width: tile, gold: gold.contains(id >> 2), style: style, label: model.settings.tileLabels)
            .shadow(color: .black.opacity(0.2), radius: tile * 0.04, y: tile * 0.03)
            .accessibilityElement()
            .accessibilityLabel(Tile.label(id))
    }

    private func indicators(_ key: String, _ tiles: [Int], in place: ScoreSheet.Place) -> some View {
        HStack(spacing: m(3)) {
            Text(t(key))
                .font(.cute(m(10.5), place == self.place ? .heavy : .bold))
                .foregroundStyle(place == self.place ? Color.rose : Color.plumSoft)
                .fixedSize()
            ForEach(tiles, id: \.self) { id in
                TileFace(id: id, width: m(17), style: style)
                    .accessibilityElement()
                    .accessibilityLabel(Tile.label(id))
            }
            if tiles.isEmpty { Text("–").font(.cute(m(10.5))).foregroundStyle(Color.plumSoft).accessibilityHidden(true) }
        }
    }
}

/// A key for each tile. In the last row there is room to take something back.
private struct TileKeys: View {
    @Bindable var model: AppModel
    var place: ScoreSheet.Place
    @Environment(\.metrics) private var m
    @Environment(\.localizer) private var t

    var body: some View {
        let hasRed = model.sheet.rules.redFives
        Grid(horizontalSpacing: 0, verticalSpacing: m(4)) {
            ForEach(0..<3) { suit in
                GridRow {
                    ForEach(0..<9) { key(suit * 9 + $0) }
                    if hasRed { key(suit * 9 + 4, isRed: true) }
                }
            }
            GridRow {
                ForEach(27..<34) { key($0) }
                HStack(spacing: m(10)) {
                    RoundButton(symbol: "delete.left.fill", label: t("calc.takeBack"), size: 33) {
                        model.feedback.play(.tap, model.settings)
                        model.sheet.takeBack(from: place)
                    }
                    .disabled(!model.sheet.canTakeBack(from: place))
                    RoundButton(symbol: "trash.fill", label: t("calc.clear"), size: 33) {
                        model.feedback.play(.tap, model.settings)
                        model.sheet.clear()
                    }
                    .disabled(model.sheet.isEmpty)
                }
                .gridCellColumns(hasRed ? 3 : 2)
            }
        }
    }

    private func key(_ kind: Int, isRed: Bool = false) -> some View {
        let can = model.sheet.canPut(kind, isRed: isRed, in: place)
        // the first copy of a five is the red one
        let id = kind * 4 + (isRed ? 0 : 1)
        return Button {
            model.feedback.play(.discard, model.settings)
            model.sheet.put(kind, isRed: isRed, in: place)
        } label: {
            TileFace(id: id, width: m(28), style: model.settings.tileStyle, label: model.settings.tileLabels)
                .shadow(color: .black.opacity(0.25), radius: m(1.5), y: m(1))
                .opacity(can ? 1 : 0.3)
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(TileKeyStyle())
        .disabled(!can)
        .accessibilityLabel(isRed ? t("calc.redFive") + " " + Tile.label(id) : Tile.label(id))
    }
}

private struct TileKeyStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.88 : 1)
            .animation(.spring(response: 0.2, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

/// How the hand was won, and the rules of the table.
private struct CalculatorOptions: View {
    @Binding var sheet: ScoreSheet
    @Environment(\.metrics) private var m
    @Environment(\.localizer) private var t

    private static let rules: [(String, WritableKeyPath<RuleConfig, Bool>)] = [
        ("redFives", \.redFives), ("openTanyao", \.openTanyao), ("doubleYakuman", \.doubleYakuman), ("kiriageMangan", \.kiriageMangan),
    ]

    var body: some View {
        VStack(spacing: m(7)) {
            bar([(false, t("result.ron")), (true, t("result.tsumo"))], $sheet.isTsumo)
            bar([(.none, t("calc.noRiichi")), (.single, t("yaku.riichi")), (.double, t("calc.doubleRiichi"))], $sheet.riichi)
                .disabled(!sheet.canRiichi)
                .opacity(sheet.canRiichi ? 1 : 0.5)
            wind("calc.seatWind", $sheet.seatWind)
            wind("calc.roundWind", $sheet.roundWind)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: m(6)), GridItem(.flexible())], spacing: m(6)) {
                chip("yaku.ippatsu", .ippatsu)
                chip(sheet.isTsumo ? "yaku.haitei" : "yaku.houtei", .lastTile)
                chip(sheet.isTsumo ? "yaku.rinshan" : "yaku.chankan", .kanTile)
                chip(sheet.seatWind == 0 ? "yaku.tenhou" : "yaku.chiihou", .firstTurn)
            }
            HStack(spacing: m(8)) {
                Text(t("calc.honba")).font(.cute(m(13))).frame(maxWidth: .infinity, alignment: .leading)
                RoundButton(symbol: "minus", label: t("calc.honba") + " −1", size: 26) { sheet.honba -= 1 }.disabled(sheet.honba == 0)
                Text("\(sheet.honba)").font(.cute(m(15), .heavy)).monospacedDigit().frame(minWidth: m(22))
                RoundButton(symbol: "plus", label: t("calc.honba") + " +1", size: 26) { sheet.honba += 1 }.disabled(sheet.honba == 99)
            }
            .padding(.horizontal, m(6))
            Text(t("lobby.rules"))
                .font(.cute(m(12), .heavy))
                .foregroundStyle(Color.rose)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, m(6))
            ForEach(CalculatorOptions.rules, id: \.0) { name, path in
                FormRow(title: t("rule.\(name)")) {
                    Toggle(t("rule.\(name)"), isOn: $sheet.rules[dynamicMember: path]).labelsHidden().tint(.rose)
                }
            }
        }
    }

    /// The bars have the colour of the background here.
    private func bar<Value: Hashable>(_ options: [(value: Value, title: String)], _ selection: Binding<Value>) -> some View {
        ChoiceBar(options: options, selection: selection, wide: true)
            .overlay(Capsule().strokeBorder(.white, lineWidth: 1.5))
    }

    private func wind(_ key: String, _ selection: Binding<Int>) -> some View {
        HStack(spacing: m(4)) {
            Text(t(key)).font(.cute(m(11))).foregroundStyle(Color.plumSoft).lineLimit(1).minimumScaleFactor(0.7).frame(width: m(38))
            bar((0..<4).map { ($0, t.wind($0)) }, selection)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(t(key))
    }

    private func chip(_ key: String, _ circumstance: ScoreSheet.Circumstance) -> some View {
        let on = sheet[circumstance]
        let can = sheet.allows(circumstance)
        return Button { sheet[circumstance].toggle() } label: {
            Text(t(key))
                .font(.cute(m(12), on ? .heavy : .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(on ? Color.white : Color.plum)
                .padding(.horizontal, m(8))
                .frame(maxWidth: .infinity)
                .frame(height: m(30))
                .background(Capsule().fill(on ? Color.rose : .white))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!can)
        .opacity(can ? 1 : 0.45)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// The yaku of the hand and who pays how much, as at the end of a hand in the game.
private struct CalculatorDetails: View {
    var value: ScoreSheet.Value
    var sheet: ScoreSheet
    var style: AppSettings.TileStyle
    var back: () -> Void
    @Environment(\.metrics) private var m
    @Environment(\.localizer) private var t

    private var payment: String {
        if !sheet.isTsumo { return t("calc.payRon", ["n": t.points(value.win.points)]) }
        if sheet.seatWind == 0 { return t("calc.payAll", ["n": t.points(value.fromOthers)]) }
        return t("calc.payTsumo", ["dealer": t.points(value.fromDealer), "others": t.points(value.fromOthers)])
    }

    var body: some View {
        VStack(spacing: m(8)) {
            ViewThatFits(in: .vertical) {
                details
                ScrollView { details }
            }
            .frame(maxHeight: .infinity)
            HStack(spacing: m(12)) {
                VStack(alignment: .leading, spacing: m(1)) {
                    Text(payment).font(.cute(m(14), .heavy))
                    Text(t("calc.sticks")).font(.cute(m(11), .medium)).foregroundStyle(Color.plumSoft)
                }
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, alignment: .leading)
                CandyButton(title: t("common.back"), symbol: "chevron.left", size: 15, action: back)
            }
        }
        .padding(m(16))
    }

    private var details: some View {
        WinDetails(
            win: value.win, doraIndicators: sheet.doraIndicators, uraIndicators: sheet.uraIndicators, style: style)
    }
}
