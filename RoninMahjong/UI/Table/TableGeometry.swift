import MahjongEngine
import QuartzCore
import UIKit

/// A point or direction on the table, in tile widths. The table is the plane z = 0 with its centre
/// at the origin; x points right, y away from the player at this device, z up.
struct Vector: Equatable {
    var x: CGFloat
    var y: CGFloat
    var z: CGFloat

    init(_ x: CGFloat, _ y: CGFloat, _ z: CGFloat = 0) {
        self.x = x
        self.y = y
        self.z = z
    }

    static func + (a: Vector, b: Vector) -> Vector { Vector(a.x + b.x, a.y + b.y, a.z + b.z) }
    static func - (a: Vector, b: Vector) -> Vector { Vector(a.x - b.x, a.y - b.y, a.z - b.z) }
    static func * (a: Vector, k: CGFloat) -> Vector { Vector(a.x * k, a.y * k, a.z * k) }
    static prefix func - (a: Vector) -> Vector { a * -1 }
    func dot(_ b: Vector) -> CGFloat { x * b.x + y * b.y + z * b.z }

    /// As seen by the player `seat` places further on: 0 = bottom, 1 = right, 2 = top, 3 = left.
    func turned(_ seat: Int) -> Vector {
        switch seat {
        case 1: return Vector(-y, x, z)
        case 2: return Vector(-x, -y, z)
        case 3: return Vector(y, -x, z)
        default: return self
        }
    }
}

/// Looks down at the table from behind the player at this device, and turns points on the table
/// into points on the screen.
struct TableCamera: Equatable {
    /// Where the centre of the table is on the screen.
    var center: CGPoint
    /// Points per tile width at the centre of the table.
    var scale: CGFloat
    /// 0 looks straight down; larger angles look from further behind the player.
    var tilt: CGFloat
    /// Distance from the centre of the table in tile widths.
    var distance: CGFloat = 30

    var position: Vector { Vector(0, -sin(tilt), cos(tilt)) * distance }

    /// Homogeneous screen coordinates (x * w, y * w, w).
    private func homogeneous(_ p: Vector, point: Bool = true) -> (x: CGFloat, y: CGFloat, w: CGFloat) {
        let up = p.y * cos(tilt) + p.z * sin(tilt)
        let near = p.z * cos(tilt) - p.y * sin(tilt)
        let w = (point ? 1 : 0) - near / distance
        return (center.x * w + scale * p.x, center.y * w - scale * up, w)
    }

    func project(_ p: Vector) -> CGPoint {
        let h = homogeneous(p)
        return CGPoint(x: h.x / h.w, y: h.y / h.w)
    }

    /// Places a flat layer on the table: its top-left corner goes to `origin`, and a point to the
    /// right or down in the layer goes `right` or `down` in the world. The layer needs its anchor
    /// point in its top-left corner. Depth is dropped, so that layers cover each other in the order
    /// they are listed in and never cut into each other.
    func transform(origin: Vector, right: Vector, down: Vector) -> CATransform3D {
        let r = homogeneous(right, point: false)
        let d = homogeneous(down, point: false)
        let o = homogeneous(origin)
        var m = CATransform3DIdentity
        m.m11 = r.x
        m.m12 = r.y
        m.m14 = r.w
        m.m21 = d.x
        m.m22 = d.y
        m.m24 = d.w
        m.m33 = 1
        m.m41 = o.x
        m.m42 = o.y
        m.m44 = o.w
        return m
    }

    /// The camera from which `points` just fit into `rect`.
    static func fitting(_ points: [Vector], in rect: CGRect, tilt: CGFloat) -> TableCamera {
        let unit = TableCamera(center: .zero, scale: 1, tilt: tilt)
        let flat = points.map(unit.project)
        let left = flat.map(\.x).min() ?? 0, right = flat.map(\.x).max() ?? 1
        let top = flat.map(\.y).min() ?? 0, bottom = flat.map(\.y).max() ?? 1
        let scale = min(rect.width / (right - left), rect.height / (bottom - top))
        return TableCamera(
            center: CGPoint(x: rect.midX - (left + right) / 2 * scale, y: rect.midY - (top + bottom) / 2 * scale),
            scale: scale, tilt: tilt)
    }
}

/// How a tile stands or lies: the centre of its body and the directions of its face.
struct TilePose: Equatable {
    static let height: CGFloat = 4.0 / 3.0
    static let depth: CGFloat = 0.66

    var center: Vector
    /// To the right and up as printed on the face, and out of the face.
    var right: Vector
    var up: Vector
    var out: Vector
}

/// Everything that lies on the table except the player's own hand, which is drawn on the glass.
struct TableScene {
    enum Kind: Equatable {
        /// `tile` is nil when only the back can be seen.
        case tile(Int?, gold: Bool)
        case stick
    }

    struct Piece: Equatable {
        /// Stays the same while a tile moves around the table.
        var id: Int
        var kind: Kind
        var pose: TilePose
        /// The last discard, which can still be called.
        var fresh = false
        /// Position (0...3) of the player who just put it down.
        var from: Int?
    }

    var pieces: [Piece] = []

    /// Half the side of the square between the ponds.
    static let core: CGFloat = 3.0
    /// Half the side of the scoreboard, and where its centre is. Seen from behind the player, the
    /// tiles in the nearest pond stand in front of a strip of the table beyond them (0.7 wide at the
    /// largest tilt). The scoreboard keeps out of it, with room for the player's riichi stick.
    static let panel: CGFloat = 2.7
    static let panelCenter = Vector(0, 0.3)
    /// How far the ponds and the hands of the others are from the centre.
    static let pond: CGFloat = core + 0.42
    static let rack: CGFloat = 8.75
    /// How far the outer side of their melds is from the centre.
    static let meldLine: CGFloat = rack + 0.72
    /// Half the side of the playing surface.
    static let edge: CGFloat = 10.1

    private static let gap: CGFloat = 1.03
    private static let rowStep: CGFloat = TilePose.height + 0.04

    /// Points that have to be on the screen.
    static let extent: [Vector] = [
        Vector(-rack, rack, TilePose.height), Vector(rack, rack, TilePose.height),
        Vector(-rack - 0.6, 0, TilePose.height), Vector(rack + 0.6, 0, TilePose.height),
        Vector(-rack - 0.6, -7.0, TilePose.height), Vector(rack + 0.6, -7.0, TilePose.height),
        Vector(-core, -pond - rowStep * 3), Vector(core, -pond - rowStep * 3),
    ]

    init(_ table: TableState) {
        let gold = Set(table.doraKinds)
        let shine = { (t: Int) in gold.contains(t >> 2) }
        let last = TableScene.lastDiscard(table)
        for (p, seat) in table.seats.enumerated() {
            addPond(p, seat, last: last, shine: shine)
            if p > 0 {
                addHand(p, seat, shown: table.result != nil && seat.hand.allSatisfy { $0.t != nil } && !seat.hand.isEmpty, shine: shine)
                addMelds(p, seat.melds, shine: shine)
            }
            if seat.riichi {
                let at = TableScene.panelCenter + Vector(0, -TableScene.panel - 0.18, 0.05).turned(p)
                pieces.append(Piece(id: 1000 + p, kind: .stick, pose: TilePose(
                    center: at, right: Vector(1, 0).turned(p), up: Vector(0, 1).turned(p), out: Vector(0, 0, 1))))
            }
        }
    }

    /// Deck position of the discard this player can call.
    private static func lastDiscard(_ table: TableState) -> Int? {
        guard let tile = table.prompt?.tile else { return nil }
        return table.seats.lazy.compactMap(\.discards.last).first { $0.t == tile && !$0.called }?.i
    }

    private mutating func addPond(_ p: Int, _ seat: SeatState, last: Int?, shine: (Int) -> Bool) {
        var x = -TableScene.core
        var sideways = false
        var shown = 0
        for d in seat.discards {
            sideways = sideways || d.riichi
            if d.called { continue }
            let row = min(shown / 6, 2)
            if shown % 6 == 0, shown < 18 { x = -TableScene.core }
            let w = sideways ? TilePose.height : 1
            let h = sideways ? 1 : TilePose.height
            // rows are aligned at the edge that faces the player
            let y = -TableScene.pond - CGFloat(row) * TableScene.rowStep - TilePose.height + h / 2
            let at = Vector(x + w / 2, y, TilePose.depth / 2).turned(p)
            pieces.append(Piece(
                id: d.i, kind: .tile(d.t, gold: shine(d.t)),
                pose: TilePose(
                    center: at,
                    right: (sideways ? Vector(0, 1) : Vector(1, 0)).turned(p),
                    up: (sideways ? Vector(-1, 0) : Vector(0, 1)).turned(p),
                    out: Vector(0, 0, 1)),
                fresh: d.i == last, from: p))
            x += w + (TableScene.gap - 1)
            shown += 1
            sideways = false
        }
    }

    private mutating func addHand(_ p: Int, _ seat: SeatState, shown: Bool, shine: (Int) -> Bool) {
        var x = TableScene.handStart(p, seat.melds)
        var tiles = seat.hand
        if let drawn = seat.drawn { tiles.append(drawn) }
        for (n, tile) in tiles.enumerated() {
            if seat.drawn != nil, n == tiles.count - 1 { x += 0.4 }
            let pose: TilePose
            if shown {
                pose = TilePose(
                    center: Vector(x + 0.5, -TableScene.rack, TilePose.depth / 2).turned(p),
                    right: Vector(1, 0).turned(p), up: Vector(0, 1).turned(p), out: Vector(0, 0, 1))
            } else {
                pose = TilePose(
                    center: Vector(x + 0.5, -TableScene.rack, TilePose.height / 2).turned(p),
                    right: Vector(1, 0).turned(p), up: Vector(0, 0, 1), out: Vector(0, -1).turned(p))
            }
            let face = shown ? tile.t : nil
            pieces.append(Piece(id: tile.i, kind: .tile(face, gold: face.map(shine) ?? false), pose: pose))
            x += TableScene.gap
        }
    }

    /// Where the melds of a player end, which lie to the right of their hand. For the player on the
    /// left that corner is behind the hand at the bottom of the screen, so their melds end just before
    /// it. Their own hand then needs the next corner, so the melds of the player across leave it free.
    private static func meldsEnd(_ p: Int) -> CGFloat {
        switch p {
        case 3: return 7.7
        case 2: return 8.2
        default: return edge - 0.35
        }
    }

    /// Where the hand of a player begins. It moves away from the melds if they need the room, and
    /// always leaves some for a drawn tile, so that it does not move again with every turn.
    private static func handStart(_ p: Int, _ melds: [Meld]) -> CGFloat {
        var end = meldsEnd(p)
        for meld in melds {
            for tile in meld.tiles where !tile.stacked { end -= (tile.sideways ? TilePose.height : 1) + gap - 1 }
            end -= 0.18
        }
        return min(1.5 - rack, end - 0.4 - CGFloat(14 - melds.count * 3) * gap)
    }

    private mutating func addMelds(_ p: Int, _ melds: [Meld], shine: (Int) -> Bool) {
        var x = TableScene.meldsEnd(p)
        for meld in melds {
            for (n, tile) in meld.tiles.enumerated().reversed() {
                let w = tile.sideways ? TilePose.height : 1
                let h = tile.sideways ? 1 : TilePose.height
                let y = -TableScene.meldLine
                if tile.stacked, n > 0 {
                    // lies above the sideways tile next to it, which comes next in this loop
                    let at = Vector(x - w / 2, y + 1.5, TilePose.depth / 2).turned(p)
                    pieces.append(piece(tile, at, p, shine))
                    continue
                }
                let at = Vector(x - w / 2, y + h / 2, TilePose.depth / 2).turned(p)
                pieces.append(piece(tile, at, p, shine))
                x -= w + (TableScene.gap - 1)
            }
            x -= 0.18
        }
    }

    private func piece(_ tile: Meld.LaidTile, _ at: Vector, _ p: Int, _ shine: (Int) -> Bool) -> Piece {
        Piece(id: tile.i, kind: .tile(tile.faceDown ? nil : tile.t, gold: !tile.faceDown && shine(tile.t)), pose: TilePose(
            center: at,
            right: (tile.sideways ? Vector(0, 1) : Vector(1, 0)).turned(p) * (tile.faceDown ? -1 : 1),
            up: (tile.sideways ? Vector(-1, 0) : Vector(0, 1)).turned(p),
            out: Vector(0, 0, tile.faceDown ? -1 : 1)))
    }
}

/// Facts about tile ids 0...135. The kind is `id >> 2`: characters, circles, bamboo, honours.
enum Tile {
    private static let honours = ["ton", "nan", "shaa", "pei", "haku", "hatsu", "chun"]

    /// The first copy of each five is the red one.
    static func isRed(_ id: Int) -> Bool { id == 16 || id == 52 || id == 88 }

    /// Name of the texture, such as `tile_ivory_man5r_gold`.
    static func art(_ id: Int, gold: Bool, style: AppSettings.TileStyle) -> String {
        art(kind: id >> 2, red: isRed(id), gold: gold, style: style)
    }

    static func art(kind: Int, red: Bool = false, gold: Bool = false, style: AppSettings.TileStyle) -> String {
        let face = kind >= 27 ? honours[kind - 27] : ["man", "pin", "sou"][kind / 9] + "\(kind % 9 + 1)" + (red ? "r" : "")
        return "tile_\(style.rawValue)_\(face)" + (gold ? "_gold" : "")
    }

    /// Short notation: 5p, E, or a dragon's letter.
    static func label(_ id: Int) -> String {
        let kind = id >> 2
        if kind >= 27 { return ["E", "S", "W", "N", "P", "F", "C"][kind - 27] }
        return "\(kind % 9 + 1)" + ["m", "p", "s"][kind / 9]
    }
}
