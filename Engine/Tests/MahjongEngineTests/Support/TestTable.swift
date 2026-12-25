import MentalPokerToolkit
@testable import MahjongEngine

/// A hand in which the test plays all four seats. Everything is encrypted as in a real game, only with
/// very small primes.
struct TestTable {
    var game: GameState
    private(set) var keys: [SeatKeys] = []
    let wall: [TileID]

    var hand: HandState { game.hand! }
    var outcome: HandOutcome { hand.outcome! }

    init(
        _ wall: [TileID], rules: RuleConfig = RuleConfig(), prepare: (inout GameState) -> Void = { _ in },
        deck: ([Packed]) -> [Packed] = { $0 }
    ) throws {
        self.wall = wall
        game = GameState(host: "host")
        let players = (0..<4).map { Player(controller: "p\($0)", name: "Player \($0)", avatar: "rin", kind: .human) }
        try game.apply(.start(players, rules, primeBits: 16), from: "host")
        prepare(&game)
        let key = PublicKey.generate(bits: 16)
        keys = try (0..<4).map { _ in try .generate(for: key) }
        try send(0, .primes(key))
        for seat in 0..<4 {
            let shuffled = keys[seat].shuffle(hand.deck, order: seat == 0 ? wall : Array(wall.indices))
            try send(seat, .shuffled(seat == 3 ? deck(shuffled) : shuffled))
        }
        for seat in 0..<4 { try send(seat, .locked(keys[seat].lock(hand.deck), fingerprints: keys[seat].fingerprints)) }
        try reveal()
    }

    mutating func send(_ seat: Int, _ event: HandEvent, from sender: String? = nil) throws {
        try game.apply(.hand(hand.number, seat: seat, event), from: sender ?? "p\(seat)")
    }

    func revealed(_ positions: [Int]) -> [RevealedTile] {
        positions.map { position in RevealedTile(position: position, keys: keys.map { $0.key(at: position) }) }
    }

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

    /// Everybody gives their keys to the new dora indicators.
    private mutating func reveal() throws {
        let positions = hand.revealing.keys.sorted()
        guard !positions.isEmpty else { return }
        for seat in 0..<4 { try send(seat, .reveal(positions.map(keys[seat].share))) }
    }

    mutating func discard(_ seat: Int, _ notation: String, riichi: Bool = false) throws {
        try send(seat, .discard(revealed(positions(notation, of: seat))[0], riichi: riichi))
        try reveal()
    }

    /// Whoever has not answered yet passes.
    mutating func pass() throws {
        while let seat = hand.window?.answers.firstIndex(of: nil) { try send(seat, .answer(.pass, hand: nil)) }
        try reveal()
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
        try send(seat, .meld(revealed(positions(notation, of: seat))))
    }

    mutating func ron(_ seat: Int) throws {
        try send(seat, .answer(.ron, hand: revealed(hand.seats[seat].tiles)))
    }

    mutating func tsumo(_ seat: Int) throws {
        try send(seat, .tsumo(revealed(hand.seats[seat].tiles)))
    }

    mutating func ankan(_ seat: Int, _ notation: String) throws {
        try send(seat, .ankan(revealed(positions(notation, of: seat))))
    }

    /// Everybody publishes their keys, which ends the hand.
    mutating func audit() throws {
        for seat in 0..<4 { try send(seat, .audit(keys[seat].allKeys)) }
    }

    mutating func ready() throws {
        for seat in 0..<4 { try send(seat, .ready) }
    }
}
