import MahjongEngine
import SwiftUI

/// The player's hand at the bottom of the screen, with the melds on the right.
/// Tap a tile to lift it and again to discard it, or swipe it up.
struct OwnHand: View {
    var seat: SeatState
    var prompt: Prompt?
    var goldKinds: Set<Int>
    var layout: TableLayout
    var settings: AppSettings
    /// Choosing the tile to discard with riichi.
    var riichi: Bool
    @Binding var lifted: Int?
    var discard: (Int) -> Void

    @State private var dragged: Int?
    @State private var lift: CGFloat = 0
    @Environment(\.metrics) private var m
    @Environment(\.localizer) private var t

    private var allowed: Set<Int> {
        guard let prompt, prompt.kind == .turn else { return [] }
        return Set(riichi ? prompt.riichi : prompt.discards)
    }

    var body: some View {
        let tiles = seat.hand + (seat.drawn.map { [$0] } ?? [])
        let w = layout.tile
        let height = w * (TilePose.height + TableLayout.thickness)
        let closed = CGFloat(tiles.count) + (seat.drawn == nil ? 0 : TableLayout.drawnGap)
        let total = closed + TableLayout.meldWidth(seat.melds)
        // centred, but the drawn tile does not push the others around
        let start = (layout.size.width - (total + (seat.drawn == nil ? 1 + TableLayout.drawnGap : 0)) * w) / 2
        ZStack(alignment: .topLeading) {
            ForEach(tiles.indices, id: \.self) { n in
                let held = tiles[n]
                if let id = held.t {
                    let x = start + (CGFloat(n) + (seat.drawn != nil && n == tiles.count - 1 ? TableLayout.drawnGap : 0) + 0.5) * w
                    tile(held.i, id)
                        .position(x: x, y: layout.handBottom - height / 2)
                }
            }
            HStack(alignment: .bottom, spacing: w * 0.22) {
                ForEach(seat.melds.indices.reversed(), id: \.self) { i in
                    MeldRow(meld: seat.melds[i], goldKinds: goldKinds, style: settings.tileStyle, tile: w * TableLayout.meldScale, label: settings.tileLabels)
                }
            }
            .frame(width: layout.size.width - layout.side, height: layout.handBottom, alignment: .bottomTrailing)
        }
        .frame(width: layout.size.width, height: layout.size.height, alignment: .topLeading)
    }

    private func tile(_ index: Int, _ id: Int) -> some View {
        let can = allowed.contains(index)
        let up = dragged == index ? min(0, lift) : lifted == index ? -layout.tile * 0.3 : 0
        return StandingTile(
            id: id, width: layout.tile * 0.985, gold: goldKinds.contains(id >> 2) || Tile.isRed(id),
            style: settings.tileStyle, label: settings.tileLabels)
            .brightness(riichi && !can ? -0.32 : 0)
            .offset(y: up)
            .animation(.spring(response: 0.2, dampingFraction: 0.7), value: up)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        guard can else { return }
                        if abs(drag.translation.height) > 6 { dragged = index }
                        lift = drag.translation.height
                    }
                    .onEnded { drag in
                        let swiped = drag.translation.height < -layout.tile * 0.75
                        let tapped = abs(drag.translation.height) < 10 && abs(drag.translation.width) < 14
                        dragged = nil
                        lift = 0
                        if can, swiped || (tapped && (lifted == index || settings.quickDiscard)) {
                            lifted = nil
                            discard(index)
                        } else if tapped {
                            lifted = lifted == index ? nil : index
                        }
                    }
            )
            .accessibilityElement()
            .accessibilityLabel(Tile.label(id))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { if can { discard(index) } }
    }
}
