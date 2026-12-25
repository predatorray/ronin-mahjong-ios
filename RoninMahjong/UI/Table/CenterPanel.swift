import MahjongEngine
import SwiftUI

/// The square in the middle of the table: round, tiles left, and the score of every player on
/// their side. Drawn flat; the camera lays it on the table.
struct CenterPanel: View {
    static let side: CGFloat = 240

    var table: TableState
    @Environment(\.localizer) private var t

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 30, style: .continuous)
        ZStack {
            shape.fill(LinearGradient(colors: [Color(hex: 0x6d3155), Color(hex: 0x3f1735)], startPoint: .top, endPoint: .bottom))
            shape.strokeBorder(LinearGradient(colors: [Color(hex: 0xffe3a1), Color(hex: 0xe5a13a)], startPoint: .top, endPoint: .bottom), lineWidth: 5)
            ForEach(0..<4) { p in
                score(table.seats[p])
                    .frame(width: CenterPanel.side - 24, height: CenterPanel.side - 24, alignment: .bottom)
                    .rotationEffect(.degrees(Double(p) * -90))
            }
            VStack(spacing: 0) {
                Text(t.round(wind: table.roundWind, kyoku: table.kyoku))
                    .font(.cute(t.language == .en ? 25 : 30, .heavy))
                    .foregroundStyle(Color(hex: 0xffe3a1))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if let left = table.tilesLeft {
                    HStack(spacing: 4) {
                        Image(systemName: "square.stack.3d.up.fill").font(.system(size: 14))
                        Text("\(left)").font(.cute(21, .heavy))
                    }
                    .foregroundStyle(.white)
                }
            }
            .frame(width: 112, height: 92)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(.black.opacity(0.25)))
        }
        .frame(width: CenterPanel.side, height: CenterPanel.side)
    }

    private func score(_ seat: SeatState) -> some View {
        HStack(spacing: 7) {
            Text(t.windLetter(seat.wind))
                .font(.cute(21, .heavy))
                .foregroundStyle(seat.wind == 0 ? .white : Color.plum)
                .frame(width: 30, height: 30)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(seat.wind == 0 ? Color.rose : Color(hex: 0xf6dfe9)))
            Text(String(seat.score))
                .font(.cute(28, .heavy))
                .monospacedDigit()
                .foregroundStyle(seat.active ? Color.plum : .white)
        }
        .padding(.horizontal, 10)
        .frame(width: 164, height: 42)
        .background {
            if seat.active {
                Capsule()
                    .fill(LinearGradient(colors: [Color(hex: 0xfff3c4), Color(hex: 0xffc64f)], startPoint: .top, endPoint: .bottom))
                    .shadow(color: Color.gold, radius: 9)
            }
        }
    }
}

extension Localizer {
    /// One letter for a wind: E or 東.
    func windLetter(_ wind: Int) -> String { String(self.wind(wind).prefix(1)) }
}
