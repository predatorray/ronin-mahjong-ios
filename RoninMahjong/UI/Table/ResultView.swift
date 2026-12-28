import MahjongEngine
import SwiftUI

/// The end of a hand: who won with what, or who was one tile away, and the new scores. When several
/// players won on the same discard, each of them gets a page.
struct ResultView: View {
    @Bindable var model: AppModel
    var table: TableState
    var result: HandResult
    /// The last hand: the standings come next.
    var last: Bool
    var showStandings: () -> Void

    /// Moves on by itself, so that nobody has to wait for a player who is away.
    private static let patience: TimeInterval = 30
    /// How much of that goes to every winner before the last one.
    private static let pagePatience: TimeInterval = 10
    /// When this page opened, and which of the winners it shows.
    @State private var opened = Date()
    @State private var page = 0
    @State private var shown = false
    @Environment(\.metrics) private var m
    @Environment(\.localizer) private var t

    private var style: AppSettings.TileStyle { model.settings.tileStyle }

    private var win: HandResult.Win? { result.wins.indices.contains(page) ? result.wins[page] : nil }
    private var moreWinners: Bool { page + 1 < result.wins.count }
    private var patience: TimeInterval {
        moreWinners ? ResultView.pagePatience : ResultView.patience - ResultView.pagePatience * Double(max(0, result.wins.count - 1))
    }

    var body: some View {
        let winner = win.map { Character.find(table.seats[$0.seat].player.avatar) }
        let width = min(m.size.width - m.sideInset * 2, m(760))
        let bust = winner == nil ? 0 : width * 0.24
        ZStack {
            Color.plum.opacity(0.62)
            if let winner {
                RadialGradient(colors: [winner.deepColor.opacity(0.9), winner.deepColor.opacity(0)], center: UnitPoint(x: 0.16, y: 0.5), startRadius: 0, endRadius: m.size.width * 0.45)
            }
            HStack(spacing: 0) {
                if let winner {
                    Bust(character: winner, height: m.size.height * (m.roomy ? 0.7 : 1.02))
                        .frame(width: bust, height: m.size.height, alignment: m.roomy ? .bottom : .top)
                        .offset(x: shown ? -m(8) : -m(60))
                        .allowsHitTesting(false)
                        .id(page)
                        .transition(.asymmetric(insertion: .move(edge: .leading).combined(with: .opacity), removal: .opacity))
                }
                card
                    .frame(width: width - bust)
            }
            .opacity(shown ? 1 : 0)
        }
        .frame(width: m.size.width, height: m.size.height)
        .clipped()
        .onAppear {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) { shown = true }
            cheer()
        }
        .onChange(of: page) { cheer() }
        .task(id: [table.hand, page]) {
            try? await Task.sleep(for: .seconds(patience))
            if !Task.isCancelled { next() }
        }
    }

    private func cheer() {
        if let win { model.feedback.speak(table.seats[win.seat].player.avatar, .win, model.settings) }
    }

    private func next() {
        if moreWinners {
            opened = Date()
            withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) { page += 1 }
        } else if last { showStandings() } else if result.waitingForMe { model.ready() }
    }

    private var card: some View {
        VStack(spacing: m(8)) {
            header
            ViewThatFits(in: .vertical) {
                details
                ScrollView { details }
            }
            .frame(maxHeight: m.roomy ? nil : .infinity)
            scores
            footer
        }
        .padding(m(12))
        .foregroundStyle(Color.plum)
        .background(RoundedRectangle(cornerRadius: m(24), style: .continuous).fill(Color.cream))
        .overlay(RoundedRectangle(cornerRadius: m(24), style: .continuous).strokeBorder(.white, lineWidth: m(3)))
        .shadow(color: .black.opacity(0.35), radius: m(16), y: m(8))
        .frame(maxHeight: m.roomy ? nil : m.size.height - m(14))
    }

    private var header: some View {
        HStack(spacing: m(10)) {
            Pill(text: t("result.header", ["wind": t.wind(result.roundWind), "kyoku": result.kyoku, "honba": result.honba]), color: .plum, size: 11)
            if result.wins.count > 1 { Pill(text: "\(page + 1)/\(result.wins.count)", color: .rose, size: 11) }
            Text(title)
                .font(.cute(m(18), .heavy))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: m(4)) {
                Text(t("result.dora")).font(.cute(m(10))).foregroundStyle(Color.plumSoft)
                ForEach(result.doraIndicators, id: \.self) { TileFace(id: $0, width: m(16), style: style) }
                if !result.uraIndicators.isEmpty {
                    Text(t("result.uraShort")).font(.cute(m(10))).foregroundStyle(Color.plumSoft).padding(.leading, m(4))
                    ForEach(result.uraIndicators, id: \.self) { TileFace(id: $0, width: m(16), style: style) }
                }
            }
        }
    }

    private var title: String {
        guard let win else { return result.draw.map { t("draw.\($0.rawValue)") } ?? "" }
        let name = table.seats[win.seat].player.name
        guard let from = win.from else { return t("result.winsTsumo", ["name": name]) }
        return t("result.winsRon", ["name": name, "from": table.seats[from].player.name])
    }

    private var details: some View {
        VStack(spacing: m(10)) {
            if let culprit = result.culprit {
                Text(t("result.culprit", ["name": table.seats[culprit].player.name]))
                    .font(.cute(m(14), .heavy))
                    .foregroundStyle(Color.rose)
            }
            if let win {
                WinDetails(
                    win: win, doraIndicators: result.doraIndicators, uraIndicators: result.uraIndicators,
                    liable: win.pao.map { table.seats[$0].player.name }, style: style
                )
                .id(page)
            }
            if result.draw != nil { draw }
        }
        .frame(maxWidth: .infinity)
    }

    /// Every player with their hand if it was complete but for one tile.
    @ViewBuilder
    private var draw: some View {
        if !result.nagashi.isEmpty {
            Text(t("result.nagashi", ["names": result.nagashi.map { table.seats[$0].player.name }.joined(separator: ", ")]))
                .font(.cute(m(14), .heavy))
                .foregroundStyle(Color.rose)
        }
        if result.draw == .exhaustive {
            VStack(spacing: m(5)) {
                ForEach(0..<4) { p in
                    let hand = result.tenpai.first { $0.seat == p }
                    HStack(spacing: m(10)) {
                        Portrait(character: .find(table.seats[p].player.avatar), face: hand == nil ? .sad : .happy, size: m(34))
                        Text(table.seats[p].player.name).font(.cute(m(13))).lineLimit(1).frame(width: m(96), alignment: .leading)
                        Pill(text: t(hand == nil ? "result.noten" : "result.tenpai"), color: hand == nil ? Color(hex: 0xb7a3af) : .jade, size: 10)
                        Spacer(minLength: 0)
                        if let hand {
                            HandRow(hand: hand.hand, melds: hand.melds, goldKinds: Set(table.doraKinds), style: style, tile: m(26))
                        }
                    }
                    .frame(height: m(38))
                }
            }
        }
    }

    private var scores: some View {
        HStack(spacing: m(6)) {
            ForEach(0..<4) { p in
                let delta = result.deltas[p]
                HStack(spacing: m(6)) {
                    Portrait(character: .find(table.seats[p].player.avatar), face: delta > 0 ? .happy : delta < 0 ? .sad : .neutral, size: m(32))
                    VStack(alignment: .leading, spacing: -m(1)) {
                        Text(table.seats[p].player.name).font(.cute(m(10), .semibold)).foregroundStyle(Color.plumSoft).lineLimit(1)
                        Text(t.points(result.scoresAfter[p])).font(.cute(m(13), .heavy)).lineLimit(1).minimumScaleFactor(0.7)
                        Text(t.signedPoints(delta))
                            .font(.cute(m(11), .heavy))
                            .foregroundStyle(delta > 0 ? Color.jade : delta < 0 ? Color(hex: 0xd23b52) : Color.plumSoft)
                    }
                    .monospacedDigit()
                    Spacer(minLength: 0)
                }
                .padding(m(5))
                .frame(maxWidth: .infinity)
                .background(RoundedRectangle(cornerRadius: m(14), style: .continuous).fill(p == 0 ? Color.blush : .white))
            }
        }
    }

    private var footer: some View {
        HStack(spacing: m(12)) {
            Spacer()
            if moreWinners || last || result.waitingForMe {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let left = max(0, Int((patience - context.date.timeIntervalSince(opened)).rounded(.up)))
                    Text(t("result.continuing", ["s": left])).font(.cute(m(12), .semibold)).foregroundStyle(Color.plumSoft)
                }
                CandyButton(title: t(moreWinners ? "result.nextWinner" : last ? "result.seeFinal" : "result.next"), symbol: "chevron.right", size: 16, symbolLast: true, action: next)
            } else {
                ProgressView().tint(.rose)
                Text(t("result.waiting")).font(.cute(m(13))).foregroundStyle(Color.plumSoft)
            }
        }
        .frame(height: m(42))
    }
}

/// The winning hand with its yaku and value.
struct WinDetails: View {
    var win: HandResult.Win
    var doraIndicators: [Int]
    var uraIndicators: [Int]
    /// Who had to pay for the others.
    var liable: String?
    var style: AppSettings.TileStyle
    @Environment(\.metrics) private var m
    @Environment(\.localizer) private var t

    private struct Line: Identifiable {
        var id: String
        var name: String
        var value: String
    }

    private var lines: [Line] {
        var out = win.yaku.map { y in
            Line(id: y.yaku.rawValue, name: t("yaku.\(y.yaku.rawValue)"),
                 value: y.yakuman > 1 ? t("result.doubleYakuman") : y.yakuman == 1 ? t("result.yakuman") : t("result.han", ["n": y.han]))
        }
        for (id, n) in [("dora", win.dora), ("aka", win.aka), ("ura", win.ura)] where n > 0 && win.yakuman == 0 {
            out.append(Line(id: "result.\(id)", name: t("result.\(id)"), value: t("result.han", ["n": n])))
        }
        return out
    }

    /// Kinds that count as dora for this hand: the ones under the wall only after riichi.
    private var gold: Set<Int> {
        Set((doraIndicators + (win.ura > 0 ? uraIndicators : [])).map { Tile.dora(after: $0 >> 2) })
    }

    var body: some View {
        let lines = lines
        let large = lines.count <= 8
        VStack(alignment: .leading, spacing: m(large ? 14 : 8)) {
            ViewThatFits(in: .horizontal) {
                ForEach([36.0, 33, 30, 28, 25, 22, 19, 16].filter { large || $0 < 30 }, id: \.self) { size in
                    HandRow(hand: win.hand, win: win.winTile, melds: win.melds, goldKinds: gold, style: style, tile: m(size))
                }
            }
            HStack(alignment: .top, spacing: m(12)) {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: m(8)), GridItem(.flexible(), spacing: m(8))], spacing: m(4)) {
                    ForEach(lines) { line in
                        HStack(spacing: m(4)) {
                            Text(line.name).lineLimit(1).minimumScaleFactor(0.6)
                            Spacer(minLength: 0)
                            Text(line.value).foregroundStyle(Color.rose).fixedSize()
                        }
                        .font(.cute(m(large ? 13.5 : 12)))
                        .padding(.horizontal, m(large ? 11 : 8))
                        .frame(height: m(large ? 27 : 23))
                        .background(Capsule().fill(Color.blush))
                    }
                }
                VStack(alignment: .trailing, spacing: 0) {
                    if win.yakuman == 0 {
                        Text(t("result.hanFu", ["han": win.han, "fu": win.fu])).font(.cute(m(13)))
                    }
                    if let limit = win.limit {
                        Text(t("limit.\(limit.rawValue)").capitalized).font(.cute(m(17), .heavy)).foregroundStyle(Color.rose)
                    }
                    PointsText(points: win.points, size: large ? 36 : 30)
                    if let liable {
                        Text(t("result.pao", ["name": liable])).font(.cute(m(10))).foregroundStyle(Color.plumSoft)
                    }
                }
                .fixedSize()
            }
        }
    }
}

/// What a hand is worth, in large digits.
struct PointsText: View {
    var points: Int
    var size: CGFloat
    @Environment(\.metrics) private var m
    @Environment(\.localizer) private var t

    var body: some View {
        Text(t.points(points))
            .font(.cute(m(size), .black))
            .foregroundStyle(LinearGradient(colors: [Color(hex: 0xff9a3d), Color(hex: 0xe8356f)], startPoint: .top, endPoint: .bottom))
    }
}

extension Tile {
    /// The kind an indicator makes dora: the next one in its suit, wind or dragon group.
    static func dora(after kind: Int) -> Int {
        switch kind {
        case 0..<27: return kind / 9 * 9 + (kind % 9 + 1) % 9
        case 27...30: return 27 + (kind - 27 + 1) % 4
        default: return 31 + (kind - 31 + 1) % 3
        }
    }
}
