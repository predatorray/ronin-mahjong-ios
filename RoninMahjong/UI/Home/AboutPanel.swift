import MahjongEngine
import SwiftUI

/// What this game is and how it is played: the rules, every yaku and the points.
struct AboutPanel: View {
    private enum Tab: PanelTab {
        case about, rules, yaku, points
        var symbol: String {
            switch self {
            case .about: return "info.circle.fill"
            case .rules: return "book.fill"
            case .yaku: return "square.stack.3d.up.fill"
            case .points: return "tablecells.fill"
            }
        }
        var title: String {
            switch self {
            case .about: return "home.about"
            case .rules: return "lobby.rules"
            case .yaku: return "guide.yaku"
            case .points: return "guide.points"
            }
        }
    }

    @Bindable var model: AppModel
    @State private var tab = Tab.about
    @Environment(\.metrics) private var m
    @Environment(\.localizer) private var t

    var body: some View {
        PanelView(title: t("guide.title"), width: 760, height: 378, close: { model.panel = nil }) {
            HStack(spacing: 0) {
                TabColumn(selection: $tab)
                ScrollView {
                    Group {
                        switch tab {
                        case .about: about
                        case .rules: RulesGuide()
                        case .yaku: YakuGuide(style: model.settings.tileStyle)
                        case .points: PointsGuide()
                        }
                    }
                    .padding(m(14))
                }
                // each tab starts at its top
                .id(tab)
                .scrollIndicatorsFlash(onAppear: true)
            }
        }
    }

    private var about: some View {
        VStack(spacing: m(14)) {
            Art.image("logo_\(t.language.rawValue)").resizable().scaledToFit().frame(height: m(100))
            Text(t("about.text")).font(.cute(m(13), .semibold)).fixedSize(horizontal: false, vertical: true)
            HStack {
                Text(t("about.credits"))
                Spacer()
                Text(t("about.version", ["v": Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1"]))
            }
            .font(.cute(m(11), .medium))
            .foregroundStyle(Color.plumSoft)
        }
        .frame(maxWidth: .infinity)
    }
}

/// How a game goes.
private struct RulesGuide: View {
    private static let topics = ["goal", "turn", "calls", "riichi", "dora", "furiten", "draw", "game"]
    @Environment(\.metrics) private var m
    @Environment(\.localizer) private var t

    var body: some View {
        VStack(spacing: m(8)) {
            ForEach(RulesGuide.topics, id: \.self) { topic in
                VStack(alignment: .leading, spacing: m(3)) {
                    Text(t("guide.\(topic)")).font(.cute(m(14), .heavy)).foregroundStyle(Color.rose)
                    Text(t("guide.\(topic)Text")).font(.cute(m(12.5), .medium)).fixedSize(horizontal: false, vertical: true)
                }
                .guideCard()
                .accessibilityElement(children: .combine)
            }
            GuideNote(key: "guide.rulesNote")
        }
    }
}

/// All the yaku with their value and a hand that has them.
private struct YakuGuide: View {
    private struct Part: Identifiable {
        var id: Int
        var title: String
        var entries: [RuleGuide.Entry]
    }

    var style: AppSettings.TileStyle
    @Environment(\.metrics) private var m
    @Environment(\.localizer) private var t

    /// 1, 2, 3 and 6 han, then the yakuman.
    private var parts: [Part] {
        let groups = Dictionary(grouping: RuleGuide.yaku) { $0.yakuman > 0 ? Int.max : $0.han }
        return groups.keys.sorted().map { han in
            Part(id: han, title: han == .max ? t("limit.yakuman").capitalized : t("result.han", ["n": han]), entries: groups[han]!)
        }
    }

    var body: some View {
        LazyVStack(spacing: m(8)) {
            GuideNote(key: "guide.yakuNote")
            ForEach(parts) { part in
                GuideHeading(text: part.title)
                ForEach(part.entries) { entry in
                    row(t("yaku.\(entry.yaku.rawValue)"), help: t("yakuHelp.\(entry.yaku.rawValue)"),
                        value: value(entry), detail: detail(entry), example: entry.example)
                }
            }
            GuideNote(key: "guide.doubleNote")
            GuideHeading(text: t("guide.extra"))
            ForEach(["dora", "aka", "ura"], id: \.self) { name in
                row(t("result.\(name)"), help: t("guide.\(name)Help"), value: t("result.han", ["n": 1]))
            }
            row(t("yaku.nagashiMangan"), help: t("ruleHelp.nagashiMangan"), value: t("limit.mangan").capitalized)
        }
    }

    private func value(_ entry: RuleGuide.Entry) -> String {
        switch entry.yakuman {
        case 0: return t("result.han", ["n": entry.han])
        case 1: return t("result.yakuman")
        default: return t("result.doubleYakuman")
        }
    }

    /// What calling tiles does to the value, if anything.
    private func detail(_ entry: RuleGuide.Entry) -> String? {
        if entry.isClosedOnly { return t("guide.closedOnly") }
        return entry.openHan < entry.han ? t("guide.openHan", ["n": entry.openHan]) : nil
    }

    private func row(_ name: String, help: String, value: String, detail: String? = nil, example: ScoreSheet? = nil) -> some View {
        VStack(alignment: .leading, spacing: m(6)) {
            HStack(alignment: .top, spacing: m(12)) {
                VStack(alignment: .leading, spacing: m(1)) {
                    Text(name).font(.cute(m(14), .heavy))
                    Text(help).font(.cute(m(11.5), .medium)).foregroundStyle(Color.plumSoft).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .trailing, spacing: m(1)) {
                    Text(value).font(.cute(m(14), .heavy)).foregroundStyle(Color.rose)
                    if let detail { Text(detail).font(.cute(m(10.5), .semibold)).foregroundStyle(Color.plumSoft) }
                }
                .fixedSize()
            }
            if let example {
                HandRow(hand: example.hand, win: example.winningTile, melds: example.melds, goldKinds: [], style: style, tile: m(23))
                    .accessibilityHidden(true)
            }
        }
        .guideCard()
        .accessibilityElement(children: .combine)
    }
}

/// What the han and fu of a hand make in points.
private struct PointsGuide: View {
    private static let fu = [25, 30, 40, 50, 60, 70]
    private static let limits: [(name: String, han: String, least: Int)] = [
        ("mangan", "5", 5), ("haneman", "6–7", 6), ("baiman", "8–10", 8), ("sanbaiman", "11–12", 11), ("yakuman", "13+", 13),
    ]

    @State private var isDealer = false
    @Environment(\.metrics) private var m
    @Environment(\.localizer) private var t

    var body: some View {
        VStack(spacing: m(8)) {
            GuideNote(key: "guide.pointsNote")
            ChoiceBar(options: [(false, t("guide.nonDealer")), (true, t("guide.dealer"))], selection: $isDealer, wide: true)
            table
                .guideCard()
            limits
                .guideCard()
            VStack(alignment: .leading, spacing: m(3)) {
                Text(t("guide.fu")).font(.cute(m(14), .heavy)).foregroundStyle(Color.rose)
                Text(t("guide.fuText")).font(.cute(m(12.5), .medium)).fixedSize(horizontal: false, vertical: true)
            }
            .guideCard()
            .accessibilityElement(children: .combine)
            GuideNote(key: "guide.tsumoNote")
        }
    }

    private var table: some View {
        Grid(horizontalSpacing: 0, verticalSpacing: m(6)) {
            GridRow {
                Color.clear.frame(height: 1)
                ForEach(PointsGuide.fu, id: \.self) { fu in
                    Text(t("guide.fuCount", ["n": fu])).foregroundStyle(Color.plumSoft).frame(maxWidth: .infinity)
                }
            }
            ForEach(1..<5) { han in
                GridRow {
                    Text(t("result.han", ["n": han])).foregroundStyle(Color.rose).frame(maxWidth: .infinity, alignment: .leading)
                    ForEach(PointsGuide.fu, id: \.self) { fu in
                        // only seven pairs have 25 fu, and they are 2 han
                        Text(han == 1 && fu == 25 ? "–" : points(han, fu)).frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .font(.cute(m(13)))
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }

    private var limits: some View {
        VStack(spacing: m(6)) {
            ForEach(PointsGuide.limits, id: \.name) { limit in
                HStack {
                    Text(t("limit.\(limit.name)").capitalized).foregroundStyle(Color.rose).frame(maxWidth: .infinity, alignment: .leading)
                    Text(t("result.han", ["n": limit.han])).foregroundStyle(Color.plumSoft).frame(maxWidth: .infinity)
                    Text(points(limit.least)).frame(maxWidth: .infinity, alignment: .trailing)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .font(.cute(m(13)))
        .monospacedDigit()
    }

    private func points(_ han: Int, _ fu: Int = 30) -> String {
        t.points(RuleGuide.ronPoints(han: han, fu: fu, isDealer: isDealer))
    }
}

private struct GuideHeading: View {
    var text: String
    @Environment(\.metrics) private var m

    var body: some View {
        Text(text)
            .font(.cute(m(15), .heavy))
            .foregroundStyle(Color.rose)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, m(6))
            .padding(.top, m(6))
            .accessibilityAddTraits(.isHeader)
    }
}

private struct GuideNote: View {
    var key: String
    @Environment(\.metrics) private var m
    @Environment(\.localizer) private var t

    var body: some View {
        Text(t(key))
            .font(.cute(m(11.5), .medium))
            .foregroundStyle(Color.plumSoft)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, m(6))
    }
}

private struct GuideCard: ViewModifier {
    @Environment(\.metrics) private var m

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, m(14))
            .padding(.vertical, m(9))
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: m(14), style: .continuous).fill(.white))
            .overlay(RoundedRectangle(cornerRadius: m(14), style: .continuous).strokeBorder(Color.blush, lineWidth: 1.5))
    }
}

extension View {
    /// The white box of a row in the guide.
    fileprivate func guideCard() -> some View { modifier(GuideCard()) }
}
