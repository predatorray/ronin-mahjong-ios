import MahjongEngine
import SwiftUI

/// The decisions other than discarding: win, riichi, calls, pass.
struct ActionBar: View {
    var prompt: Prompt
    var goldKinds: Set<Int>
    var style: AppSettings.TileStyle
    @Binding var riichi: Bool
    var act: (TableAction) -> Void

    /// A call with several possible sets, being chosen from.
    @State private var choosing: Prompt.Action?
    @Environment(\.metrics) private var m
    @Environment(\.localizer) private var t

    var body: some View {
        VStack(alignment: .trailing, spacing: m(8)) {
            if let choosing {
                HStack(spacing: m(10)) {
                    ForEach(options(choosing).indices, id: \.self) { i in
                        let option = options(choosing)[i]
                        Button {
                            act(.option(option))
                        } label: {
                            choice(option)
                        }
                        .buttonStyle(CandyButtonStyle(candy: .milk, radius: m(12), depth: m(3)))
                    }
                }
            }
            HStack(spacing: m(10)) {
                if prompt.tsumo { button("action.tsumo", .cherry, big: true) { act(.tsumo) } }
                if prompt.ron { button("action.ron", .cherry, big: true) { act(.ron) } }
                if !prompt.riichi.isEmpty {
                    button(riichi ? "action.cancelRiichi" : "action.riichi", riichi ? .milk : .honey) { riichi.toggle() }
                }
                if !riichi {
                    call("action.pon", [.pon], .sky)
                    call("action.chi", [.chi], .mint)
                    call("action.kan", [.kan, .ankan, .kakan], .grape)
                    if prompt.kyuushu { button("action.kyuushu", .milk) { act(.kyuushu) } }
                }
                if prompt.kind == .call { button("action.pass", .milk) { act(.pass) } }
            }
        }
        .onChange(of: prompt.id) { choosing = nil }
    }

    private func options(_ action: Prompt.Action) -> [Prompt.Option] {
        let same: Set<Prompt.Action> = action == .kan || action == .ankan || action == .kakan ? [.kan, .ankan, .kakan] : [action]
        return prompt.options.filter { same.contains($0.action) }
    }

    @ViewBuilder
    private func call(_ key: String, _ actions: [Prompt.Action], _ candy: Candy) -> some View {
        let found = prompt.options.filter { actions.contains($0.action) }
        if let first = found.first {
            button(key, candy) {
                if found.count == 1 { act(.option(first)) } else { choosing = choosing == nil ? first.action : nil }
            }
        }
    }

    private func button(_ key: String, _ candy: Candy, big: Bool = false, action: @escaping () -> Void) -> some View {
        CandyButton(title: t(key), candy: candy, size: big ? 23 : 19, action: action)
    }

    /// The tiles from the hand, with the called tile standing out.
    private func choice(_ option: Prompt.Option) -> some View {
        HStack(alignment: .bottom, spacing: m(1)) {
            ForEach(option.tiles, id: \.self) { face($0) }
            if let tile = prompt.tile {
                face(tile)
                    .overlay(RoundedRectangle(cornerRadius: m(3)).strokeBorder(Color.rose, lineWidth: m(2)))
                    .padding(.leading, m(5))
            }
        }
        .padding(m(7))
    }

    private func face(_ id: Int) -> some View {
        TileFace(id: id, width: m(27), gold: goldKinds.contains(id >> 2) || Tile.isRed(id), style: style)
    }
}

/// Seconds left for a decision, from ten seconds on.
struct Countdown: View {
    var prompt: Prompt
    @Environment(\.metrics) private var m

    var body: some View {
        if let deadline = prompt.deadline {
            TimelineView(.periodic(from: .now, by: 0.25)) { context in
                let left = max(0, deadline.timeIntervalSince(context.date))
                let share = min(1, left / max(1, prompt.total))
                Text("\(Int(left.rounded(.up)))")
                    .font(.cute(m(16), .heavy))
                    .monospacedDigit()
                    .foregroundStyle(left <= 5 ? Color(hex: 0xe5283f) : Color.plum)
                    .frame(width: m(36), height: m(36))
                    .background(Circle().fill(Color.cream))
                    .overlay(Circle().inset(by: m(2)).stroke(Color.blush, lineWidth: m(4)))
                    .overlay(
                        Circle().inset(by: m(2)).trim(from: 0, to: share)
                            .stroke(left <= 5 ? Color(hex: 0xe5283f) : Color.rose, style: StrokeStyle(lineWidth: m(4), lineCap: .round))
                            .rotationEffect(.degrees(-90))
                    )
                    .shadow(color: .black.opacity(0.25), radius: m(3), y: m(2))
            }
        }
    }
}
