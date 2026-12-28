import MahjongEngine
import SwiftUI

/// Where things go on the table screen, for any screen size.
struct TableLayout: Equatable {
    var size: CGSize
    var side: CGFloat
    /// Width of a tile in the player's hand, and the line its bottom edge stands on.
    var tile: CGFloat
    var handBottom: CGFloat
    var camera: TableCamera
    /// The melds of the player on the right reach into the far corner.
    var cornerTaken: Bool
    /// Centre of the player's portrait, and where the play aids next to it begin.
    var portrait: CGFloat
    var aids: CGFloat

    /// Melds next to the hand are a little smaller than the hand.
    static let meldScale: CGFloat = 0.8
    static let drawnGap: CGFloat = 0.35
    /// What can be seen of the top of a tile that stands in the hand, in tile widths.
    static let thickness: CGFloat = 0.17

    init(_ m: Metrics, melds: [Meld] = [], right: [Meld] = [], left: [Meld] = []) {
        cornerTaken = !right.isEmpty
        size = m.size
        side = m.sideInset
        // clear of the strip where the swipe to the home screen starts, as tiles are swiped up too
        handBottom = m.size.height - (m.safe.bottom > 0 ? m.safe.bottom + m(6) : m(7))
        let width = m.size.width - side * 2
        let units = 14.6 + TableLayout.meldWidth(melds)
        tile = min(width / (units - CGFloat(melds.count) * 3), m.size.height * 0.125)
        // the table does not jump when a call changes the hand
        let usual = min(width / 14.6, m.size.height * 0.125)
        let top = m(m.roomy ? 58 : 8) + m.safe.top
        let bottom = handBottom - usual * (TilePose.height + TableLayout.thickness) - m(6)
        let rect = CGRect(x: side, y: top, width: width, height: bottom - top)
        let aspect = rect.width / rect.height
        let tilt = min(max(36 + (aspect - 1.5) * 15, 34), 50)
        camera = .fitting(TableScene.extent, in: rect, tilt: tilt * .pi / 180)
        portrait = side + m(30)
        aids = portrait + m(36)
        if !left.isEmpty {
            // the melds of the player on the left reach down to the hand: the play aids go to the
            // inner side of them, and so does the portrait if there is no room on the outer side
            let width = left.contains { $0.type == .kakan } ? 2 : TilePose.height
            let outer = camera.project(Vector(-TableScene.meldLine, -6.5)).x
            let inner = camera.project(Vector(width - TableScene.meldLine, -5.5, TilePose.depth)).x + m(8)
            if portrait + m(23) > outer {
                portrait = inner + m(23)
                aids = portrait + m(36)
            } else {
                aids = inner
            }
        }
    }

    var handTop: CGFloat { handBottom - tile * (TilePose.height + TableLayout.thickness) }

    static func meldWidth(_ melds: [Meld]) -> CGFloat {
        melds.reduce(0) { sum, meld in
            sum + 0.22 + meld.tiles.filter { !$0.stacked }.reduce(0) { $0 + ($1.sideways ? TilePose.height : 1) * meldScale }
        }
    }

    /// Centre of the plate of a player.
    func plate(_ seat: Int, _ m: Metrics) -> CGPoint {
        let r = m(30)
        switch seat {
        case 1:
            let hand = camera.project(Vector(TableScene.rack + 0.8, 2, 1))
            return CGPoint(x: min(max(hand.x + m(46), size.width - side - m(120)), size.width - side - r), y: hand.y)
        case 2:
            let hand = camera.project(Vector(TableScene.rack - 1, TableScene.rack, 1))
            let corner = camera.project(Vector(TableScene.edge, TableScene.edge - 1, 1))
            return CGPoint(x: cornerTaken ? corner.x + m(34) : hand.x + m(56), y: max(hand.y + m(8), r + m(8)))
        case 3:
            let hand = camera.project(Vector(-TableScene.rack - 0.8, 2, 1))
            return CGPoint(x: max(min(hand.x - m(46), side + m(120)), side + r), y: hand.y + m(m.roomy ? 0 : 14))
        default:
            return CGPoint(x: portrait, y: handTop - r - m(12))
        }
    }
}
