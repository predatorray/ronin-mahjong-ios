import MahjongEngine
import SwiftUI

/// The front of a tile, drawn flat.
struct TileFace: View {
    var id: Int
    var width: CGFloat
    var gold = false
    var style: AppSettings.TileStyle
    var label = false

    var body: some View {
        Art.image(Tile.art(id, gold: gold, style: style))
            .resizable()
            .frame(width: width, height: width * TilePose.height)
            .overlay(alignment: .topTrailing) {
                if label {
                    Text(Tile.label(id))
                        .font(.cute(width * 0.24, .heavy))
                        .foregroundStyle(style == .ivory ? Color.plumSoft : Color.white.opacity(0.8))
                        .padding(.trailing, width * 0.09)
                        .padding(.top, width * 0.02)
                }
            }
    }
}

/// The back of a tile, drawn flat.
struct TileBack: View {
    var width: CGFloat

    var body: some View {
        Art.image("tile_back")
            .resizable()
            .frame(width: width, height: width * TilePose.height)
    }
}

/// A tile standing in the player's hand: the front, and a little of the top.
struct StandingTile: View {
    var id: Int
    var width: CGFloat
    var gold = false
    var style: AppSettings.TileStyle
    var label = false

    var body: some View {
        let radius = width * 0.12
        let height = width * TilePose.height
        let thickness = width * TableLayout.thickness
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: radius)
                .fill(LinearGradient(colors: [Color(hex: 0xf2648f), Color(hex: 0xc93268)], startPoint: .top, endPoint: .bottom))
                .frame(width: width, height: height)
                .offset(y: -thickness)
            RoundedRectangle(cornerRadius: radius)
                .fill(style == .ivory ? Color(hex: 0xddd0b8) : Color(hex: 0x4a4a50))
                .frame(width: width, height: height)
                .offset(y: -thickness * 0.55)
            TileFace(id: id, width: width, gold: gold, style: style, label: label)
                .overlay(RoundedRectangle(cornerRadius: radius).strokeBorder(.black.opacity(0.08), lineWidth: 0.7))
        }
        .frame(width: width, height: height + thickness, alignment: .bottom)
        .shadow(color: .black.opacity(0.25), radius: width * 0.05, y: width * 0.03)
    }
}

/// A row of tiles with melds, as in results: closed tiles, the winning tile, then the melds.
struct HandRow: View {
    var hand: [Int]
    var win: Int?
    var melds: [Meld]
    var goldKinds: Set<Int>
    var style: AppSettings.TileStyle
    var tile: CGFloat

    var body: some View {
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(hand, id: \.self) { face($0) }
            if let win {
                face(win)
                    .overlay(RoundedRectangle(cornerRadius: tile * 0.12).strokeBorder(Color.rose, lineWidth: tile * 0.07))
                    .padding(.leading, tile * 0.3)
            }
            ForEach(melds.indices, id: \.self) { i in
                MeldRow(meld: melds[i], goldKinds: goldKinds, style: style, tile: tile * 0.86)
                    .padding(.leading, tile * 0.3)
            }
        }
    }

    private func face(_ id: Int) -> some View {
        TileFace(id: id, width: tile, gold: goldKinds.contains(id >> 2) || Tile.isRed(id), style: style)
            .shadow(color: .black.opacity(0.2), radius: tile * 0.04, y: tile * 0.03)
    }
}

/// The tiles of a call, with the called tile lying sideways.
struct MeldRow: View {
    var meld: Meld
    var goldKinds: Set<Int>
    var style: AppSettings.TileStyle
    var tile: CGFloat
    var label = false

    var body: some View {
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(meld.tiles.indices, id: \.self) { n in
                let t = meld.tiles[n]
                if !t.stacked {
                    if t.sideways {
                        VStack(spacing: 0) {
                            if n + 1 < meld.tiles.count, meld.tiles[n + 1].stacked { lying(meld.tiles[n + 1]) }
                            lying(t)
                        }
                    } else {
                        face(t)
                    }
                }
            }
        }
    }

    private func lying(_ t: Meld.LaidTile) -> some View {
        face(t)
            .rotationEffect(.degrees(-90))
            .frame(width: tile * TilePose.height, height: tile)
    }

    @ViewBuilder
    private func face(_ t: Meld.LaidTile) -> some View {
        Group {
            if t.faceDown {
                TileBack(width: tile)
            } else {
                TileFace(id: t.t, width: tile, gold: goldKinds.contains(t.t >> 2) || Tile.isRed(t.t), style: style, label: label)
            }
        }
        .shadow(color: .black.opacity(0.2), radius: tile * 0.04, y: tile * 0.03)
    }
}

/// Tiles a hand waits for, with the number that may still come.
struct WaitList: View {
    var waits: [Wait]
    var furiten: Bool
    var style: AppSettings.TileStyle
    @Environment(\.metrics) private var m
    @Environment(\.localizer) private var t

    var body: some View {
        HStack(spacing: m(5)) {
            if furiten {
                Pill(text: t("table.furiten"), color: Color(hex: 0xd23b52), size: 10)
            } else {
                Text(t("table.waits")).font(.cute(m(11))).foregroundStyle(Color.plumSoft)
            }
            // many waits: smaller tiles in one row
            let size = m(waits.count > 7 ? 16 : 20)
            ForEach(waits, id: \.kind) { wait in
                VStack(spacing: 0) {
                    TileFace(id: wait.kind * 4 + 1, width: size, style: style)
                    Text("\(wait.left)")
                        .font(.cute(m(10), .heavy))
                        .foregroundStyle(wait.left > 0 ? Color.plum : Color(hex: 0xd23b52))
                }
                .opacity(wait.left > 0 ? 1 : 0.55)
            }
        }
        .padding(.horizontal, m(9))
        .padding(.vertical, m(4))
        .background(RoundedRectangle(cornerRadius: m(12), style: .continuous).fill(Color.cream.opacity(0.95)))
        .shadow(color: .black.opacity(0.25), radius: m(4), y: m(2))
    }
}
