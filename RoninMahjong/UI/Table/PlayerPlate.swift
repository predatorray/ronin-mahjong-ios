import MahjongEngine
import SwiftUI

/// A player at the table: portrait, name, riichi and connection.
struct PlayerPlate: View {
    var seat: SeatState
    var mood: Character.Face
    var size: CGFloat
    var offline: () -> Void
    @Environment(\.metrics) private var m
    @Environment(\.localizer) private var t

    var body: some View {
        let character = Character.find(seat.player.avatar)
        VStack(spacing: -m(7)) {
            Portrait(character: character, face: mood, size: size, ring: seat.active ? .gold : .white)
                .overlay {
                    if seat.active { Circle().stroke(Color.gold.opacity(0.6), lineWidth: m(5)).blur(radius: m(3)) }
                }
                .saturation(seat.disconnected ? 0 : 1)
                .overlay(alignment: .topTrailing) {
                    if seat.riichi {
                        Text(t("action.riichi"))
                            .font(.cute(m(9), .heavy))
                            .foregroundStyle(.white)
                            .fixedSize()
                            .padding(.horizontal, m(5))
                            .padding(.vertical, m(1))
                            .background(Capsule().fill(Color(hex: 0xe5283f)))
                            .overlay(Capsule().strokeBorder(.white, lineWidth: 1))
                            .offset(x: m(12), y: -m(3))
                    }
                }
            if seat.disconnected {
                Button(action: offline) { Pill(text: t("table.offline"), symbol: "wifi.slash", color: Color(hex: 0xb23a52), size: 10) }
                    .buttonStyle(.plain)
            } else {
                Text(seat.player.name)
                    .font(.cute(m(10.5)))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .padding(.horizontal, m(8))
                    .padding(.vertical, m(1.5))
                    .frame(maxWidth: m(86))
                    .fixedSize()
                    .background(Capsule().fill(Color.plum.opacity(0.85)))
            }
        }
    }
}

/// What a player just called, next to their portrait.
struct CallBubble: View {
    var text: String
    var color: Color
    var size: CGFloat = 24
    @Environment(\.metrics) private var m

    var body: some View {
        Text(text)
            .font(.cute(m(size), .black))
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.25), radius: 0, y: m(1.5))
            .fixedSize()
            .padding(.horizontal, m(16))
            .padding(.vertical, m(5))
            .background(Capsule().fill(color))
            .overlay(Capsule().strokeBorder(.white, lineWidth: m(3)))
            .shadow(color: .black.opacity(0.3), radius: m(6), y: m(3))
            .rotationEffect(.degrees(-5))
            .transition(.scale(scale: 0.3).combined(with: .opacity))
    }
}

/// Riichi, ron and tsumo: the character rushes across the screen.
struct CutIn: View {
    var character: Character
    var line: Character.Line
    var fromLeft: Bool
    @Environment(\.metrics) private var m
    @Environment(\.localizer) private var t

    var body: some View {
        let h = m.size.height
        let band = h * 0.46
        ZStack {
            LinearGradient(
                stops: [.init(color: character.accentColor.opacity(0), location: 0), .init(color: character.accentColor, location: 0.18),
                        .init(color: character.deepColor, location: 0.6), .init(color: character.deepColor.opacity(0), location: 1)],
                startPoint: .leading, endPoint: .trailing)
                .frame(height: band)
                .overlay(alignment: .top) { Rectangle().fill(.white.opacity(0.85)).frame(height: m(3)) }
                .overlay(alignment: .bottom) { Rectangle().fill(.white.opacity(0.85)).frame(height: m(3)) }
            HStack(spacing: m(6)) {
                Bust(character: character, height: band * 1.75)
                    .frame(height: band, alignment: .top)
                    .clipped()
                VStack(alignment: .leading, spacing: 0) {
                    Text(title)
                        .font(.cute(m(58), .black))
                        .foregroundStyle(LinearGradient(colors: [.white, Color(hex: 0xffe49b)], startPoint: .top, endPoint: .bottom))
                        .shadow(color: character.accentColor, radius: 0, x: m(2.5), y: m(2.5))
                        .shadow(color: .black.opacity(0.35), radius: m(6), y: m(3))
                    Text(character.line(line, t.language))
                        .font(.cute(m(17), .heavy))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.4), radius: m(2), y: 1)
                }
                .fixedSize()
            }
        }
        .rotationEffect(.degrees(-3))
        .frame(width: m.size.width * 1.1, height: h)
        .frame(width: m.size.width, height: h)
        .clipped()
        .transition(.asymmetric(insertion: .move(edge: fromLeft ? .leading : .trailing).combined(with: .opacity), removal: .opacity))
    }

    private var title: String {
        switch line {
        case .ron: return t("action.ron")
        case .tsumo: return t("action.tsumo")
        default: return t("action.riichi") + "!"
        }
    }
}
