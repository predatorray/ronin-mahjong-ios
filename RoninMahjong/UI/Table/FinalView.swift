import MahjongEngine
import SwiftUI

/// The end of the game: the winner celebrates next to the standings.
struct FinalView: View {
    @Bindable var model: AppModel
    var table: TableState
    var standings: [Standing]
    @State private var shown = false
    @Environment(\.metrics) private var m
    @Environment(\.localizer) private var t

    var body: some View {
        let winner = Character.find(table.seats[standings[0].seat].player.avatar)
        ZStack {
            Scenery(character: winner, petals: true)
            HStack(spacing: 0) {
                ZStack(alignment: .bottom) {
                    Bust(character: winner, height: m.size.height * (m.roomy ? 0.92 : 1.08))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: m.roomy ? .bottom : .top)
                        .scaleEffect(shown ? 1 : 0.92, anchor: .bottom)
                    SpeechBubble(text: winner.line(.win, t.language))
                        .padding(.bottom, m(22))
                }
                .frame(width: m.size.width * 0.44)
                VStack(spacing: m(8)) {
                    Text(t("final.title"))
                        .font(.cute(m(28), .black))
                        .foregroundStyle(winner.accentColor)
                        .shadow(color: .white, radius: 0, y: m(2))
                    ForEach(standings.indices, id: \.self) { i in
                        row(standings[i], winner)
                            .offset(x: shown ? 0 : m.size.width * 0.5)
                            .animation(.spring(response: 0.5, dampingFraction: 0.78).delay(Double(i) * 0.1), value: shown)
                    }
                    Text(t("final.caption", ["n": table.handsPlayed, "uma": uma]))
                        .font(.cute(m(11), .semibold))
                        .foregroundStyle(Color.plum.opacity(0.7))
                        .multilineTextAlignment(.center)
                    CandyButton(title: t("final.home"), symbol: "house.fill", size: 18) { model.leave() }
                }
                .frame(maxWidth: m(400))
                .padding(.trailing, m.sideInset)
                .frame(maxWidth: .infinity)
            }
        }
        .frame(width: m.size.width, height: m.size.height)
        .clipped()
        .onAppear {
            withAnimation(.spring(response: 0.6, dampingFraction: 0.7)) { shown = true }
        }
        .task {
            let first = table.seats[standings[0].seat].player.avatar
            let loser = table.seats[standings[standings.count - 1].seat].player.avatar
            try? await Task.sleep(for: .seconds(0.5))
            if Task.isCancelled { return }
            let length = model.feedback.speak(first, .win, model.settings)
            try? await Task.sleep(for: .seconds(length + 0.35))
            if Task.isCancelled { return }
            model.feedback.speak(loser, .lose, model.settings)
        }
    }

    private var uma: String {
        (model.snapshot?.rules.uma ?? []).map { $0 > 0 ? "+\($0)" : "\($0)" }.joined(separator: "/")
    }

    private func row(_ s: Standing, _ winner: Character) -> some View {
        let player = table.seats[s.seat].player
        let first = s.rank == 1
        return HStack(spacing: m(10)) {
            ZStack {
                if first { Image(systemName: "crown.fill").font(.system(size: m(24))).foregroundStyle(Color.gold) }
                Text("\(s.rank)")
                    .font(.cute(m(first ? 15 : 22), .black))
                    .foregroundStyle(first ? .white : Color.plumSoft)
                    .shadow(color: first ? Color(hex: 0xa86400) : .clear, radius: 0, y: 1)
                    .offset(y: first ? m(3) : 0)
            }
            .frame(width: m(32))
            Portrait(character: .find(player.avatar), face: first ? .happy : s.rank == 4 ? .sad : .neutral, size: m(first ? 46 : 38), ring: first ? .gold : .white)
            VStack(alignment: .leading, spacing: 0) {
                Text(player.name).font(.cute(m(15), .heavy)).lineLimit(1)
                Text(t("final.points", ["n": t.points(s.score)])).font(.cute(m(12), .semibold)).foregroundStyle(Color.plumSoft)
            }
            Spacer(minLength: 0)
            Text((s.points > 0 ? "+" : "") + String(format: "%.1f", s.points))
                .font(.cute(m(20), .black))
                .monospacedDigit()
                .foregroundStyle(s.points >= 0 ? Color.jade : Color(hex: 0xd23b52))
        }
        .foregroundStyle(Color.plum)
        .padding(.horizontal, m(12))
        .padding(.vertical, m(4))
        .background(RoundedRectangle(cornerRadius: m(18), style: .continuous).fill(Color.cream.opacity(first ? 1 : 0.9)))
        .overlay(RoundedRectangle(cornerRadius: m(18), style: .continuous).strokeBorder(player.isMe ? winner.accentColor : .white, lineWidth: m(2)))
        .shadow(color: winner.accentColor.opacity(0.25), radius: m(5), y: m(3))
    }
}
