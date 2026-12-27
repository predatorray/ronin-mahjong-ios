@testable import MahjongEngine

/// A hand in which the test plays all four seats. Everything is encrypted as in a real game.
struct TestTable {
    var game: GameState
    let keys = (0..<4).map { _ in SeatKeys() }
    let wall: [TileID]

    var hand: HandState { game.hand! }
    var outcome: HandOutcome { hand.outcome! }

    /// - Parameter cheat: changes what a seat does while dealing.
    init(
        _ wall: [TileID], rules: RuleConfig = RuleConfig(), prepare: (inout GameState) -> Void = { _ in },
        cheat: (Int, HandEvent) -> HandEvent = { $1 }
    ) throws {
        self.wall = wall
        game = GameState(host: "host")
        let players = (0..<4).map { Player(controller: "p\($0)", name: "Player \($0)", avatar: "rin", kind: .human) }
        try game.apply(.start(players, rules), from: "host")
        prepare(&game)
        for seat in 0..<4 {
            let order = seat == 0 ? wall : Array(wall.indices)
            try send(seat, cheat(seat, .shuffled(keys[seat].shuffle(hand.deck, order: order))))
        }
        for seat in 0..<4 {
            try send(seat, cheat(seat, .locked(keys[seat].lock(hand.deck), fingerprints: keys[seat].fingerprints)))
        }
    }

    /// Everybody gives the keys that are needed next.
    mutating func send(_ seat: Int, _ event: HandEvent, from sender: String? = nil) throws {
        try game.apply(.hand(hand.number, seat: seat, event), from: sender ?? "p\(seat)")
        for seat in 0..<4 {
            let owed = hand.owedKeys(of: seat)
            guard !owed.isEmpty else { continue }
            try game.apply(.hand(hand.number, seat: seat, .keys(owed.map(keys[seat].share))), from: "p\(seat)")
        }
    }

    func shares(_ positions: [Int], of seat: Int) -> [KeyShare] { positions.map(keys[seat].share) }

    func held(_ seat: Int) -> [HeldTile] {
        hand.seats[seat].tiles.map { HeldTile(position: $0, tile: wall[$0]) }
    }

    /// The places of these tiles in the hand of a seat, the last drawn first.
    func positions(_ notation: String, of seat: Int) -> [Int] {
        var left = hand.seats[seat].tiles
        return kinds(notation).map { kind in
            guard let i = left.lastIndex(where: { Tile.kind(wall[$0]) == kind }) else {
                fatalError("player \(seat) has no \(Kind.name(kind))")
            }
            return left.remove(at: i)
        }
    }

    mutating func discard(_ seat: Int, _ notation: String, riichi: Bool = false) throws {
        try send(seat, .discard(shares(positions(notation, of: seat), of: seat)[0], riichi: riichi))
    }

    /// Whoever has not answered yet passes.
    mutating func pass() throws {
        while let seat = hand.window?.answers.firstIndex(of: nil) { try send(seat, .answer(.pass, hand: nil)) }
    }

    /// Discards a tile that nobody calls.
    mutating func play(_ seat: Int, _ notation: String, riichi: Bool = false) throws {
        try discard(seat, notation, riichi: riichi)
        try pass()
    }

    /// These players discard the tiles that they draw.
    mutating func playDrawn(_ seats: Int...) throws {
        for seat in seats { try play(seat, Kind.name(Tile.kind(wall[hand.drawn!]))) }
    }

    mutating func call(_ seat: Int, _ answer: CallAnswer, _ notation: String) throws {
        try send(seat, .answer(answer, hand: nil))
        try pass()
        try send(seat, .meld(shares(positions(notation, of: seat), of: seat)))
    }

    mutating func ron(_ seat: Int) throws {
        try send(seat, .answer(.ron, hand: shares(hand.seats[seat].tiles, of: seat)))
    }

    mutating func tsumo(_ seat: Int) throws {
        try send(seat, .tsumo(shares(hand.seats[seat].tiles, of: seat)))
    }

    mutating func ankan(_ seat: Int, _ notation: String) throws {
        try send(seat, .ankan(shares(positions(notation, of: seat), of: seat)))
    }

    /// Everybody publishes their keys, which ends the hand.
    mutating func audit() throws {
        for seat in 0..<4 { try send(seat, .audit(seed: keys[seat].seed)) }
    }

    mutating func ready() throws {
        for seat in 0..<4 { try send(seat, .ready) }
    }
}
