@testable import MahjongEngine

/// Tiles in the usual notation: "123m0p11z" are 1-2-3 of characters, a red five of circles and two east
/// winds.
struct TileBox {
    private(set) var left = Set(0..<Tile.count)

    /// Takes tiles out of the box, the first copy of each that is left. Red fives come last.
    mutating func take(_ notation: String) -> [TileID] {
        parse(notation).map { kind, isRed in
            let copies = left.filter { Tile.kind($0) == kind }
            guard let tile = copies.filter({ Tile.isRed($0) == isRed }).min() ?? copies.min() else {
                fatalError("no \(Kind.name(kind)) left")
            }
            left.remove(tile)
            return tile
        }
    }
}

private func parse(_ notation: String) -> [(kind: TileKind, isRed: Bool)] {
    var result: [(TileKind, Bool)] = []
    var digits: [Int] = []
    for character in notation where character != " " {
        if let digit = character.wholeNumberValue {
            digits.append(digit)
        } else {
            let suit = ["m": 0, "p": 9, "s": 18, "z": 27][character]!
            result += digits.map { ($0 == 0 ? suit + 4 : suit + $0 - 1, $0 == 0) }
            digits = []
        }
    }
    return result
}

func tiles(_ notation: String) -> [TileID] {
    var box = TileBox()
    return box.take(notation)
}

func kinds(_ notation: String) -> [TileKind] { parse(notation).map(\.kind) }
func kind(_ notation: String) -> TileKind { kinds(notation)[0] }

/// A wall that brings about what a test needs: the tile at each position. What is not given, also in the
/// hands, is random, but the same every time. The first player is the dealer.
func wall(_ hands: [String], draws: String = "", kanDraws: String = "", dora: String = "", ura: String = "") -> [TileID] {
    var box = TileBox()
    var wall = [TileID?](repeating: nil, count: Tile.count)
    func place(_ notation: String, at start: Int) {
        for (i, tile) in box.take(notation).enumerated() { wall[start + i] = tile }
    }
    for (seat, hand) in hands.enumerated() {
        precondition(kinds(hand).count <= 13, hand)
        place(hand, at: seat * 13)
    }
    place(draws, at: Wall.firstDraw)
    place(kanDraws, at: Wall.kanDraws)
    place(dora, at: Wall.doraIndicators)
    place(ura, at: Wall.uraIndicators)
    var random = SeededGenerator(seed: 99)
    var rest = box.left.sorted().shuffled(using: &random)
    return wall.map { $0 ?? rest.removeLast() }
}

struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    /// SplitMix64
    mutating func next() -> UInt64 {
        state &+= 0x9e37_79b9_7f4a_7c15
        var z = state
        z = (z ^ (z >> 30)) &* 0xbf58_476d_1ce4_e5b9
        z = (z ^ (z >> 27)) &* 0x94d0_49bb_1331_11eb
        return z ^ (z >> 31)
    }
}
