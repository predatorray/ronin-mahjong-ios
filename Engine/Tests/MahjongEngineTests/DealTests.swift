import Foundation
import Testing
@testable import MahjongEngine

/// The fair deal, and what happens to whoever tries to cheat.
struct DealTests {
    // MARK: The cipher

    @Test func keysCanBeTakenOffInAnyOrder() {
        let tile = Card.tiles[7]
        let keys = (0..<4).map { SeatKeys().share($0).key }
        let hidden = keys.reduce(tile) { $0.multiplied(by: $1) }
        #expect(hidden != tile)
        for order in [[0, 1, 2, 3], [3, 1, 0, 2]] {
            #expect(order.reduce(hidden) { $0.multiplied(by: keys[$1].inverse) } == tile)
            // the keys that are published are the opposite ones
            let locked = order.reduce(tile) { $0.multiplied(by: keys[$1].inverse) }
            #expect(keys.reduce(locked) { $0.multiplied(by: $1) } == tile)
        }
    }

    @Test func allTilesAreDifferentAndTheSameEverywhere() {
        #expect(Set(Card.tiles).count == Tile.count)
        // another value would mean that this version cannot play with older ones
        #expect(Card.tiles[0].rawValue.map { String(format: "%02x", $0) }.joined()
            == "36ad395ce651fad7a517b3a624482dabad96c4074346b051cfbb3420670e9a0f")
    }

    @Test func aBrokenCardIsNoTile() {
        // points of a small order, which would show through the encryption
        for value in [0, 1] as [UInt8] {
            let card = Card(rawValue: Data([value] + [UInt8](repeating: 0, count: 31)))
            #expect(card.multiplied(by: SeatKeys().share(0).key).rawValue == Data(count: 32))
        }
        #expect(Card(rawValue: Data([1, 2, 3])).multiplied(by: SeatKeys().share(0).key).rawValue == Data(count: 32))
    }

    // MARK: Who sees what

    @Test func onlyThePlayerWhoHoldsATileCanReadIt() throws {
        let table = try TestTable(wall(HandTests.slow))
        let hand = table.hand
        for seat in 0..<4 {
            for position in hand.seats[seat].tiles {
                #expect(GameState.seats.filter { hand.isReadable(position, by: $0) } == [seat])
                #expect(hand.keys[position][seat] == nil && hand.decrypt(position) == nil)
                #expect(hand.decrypt(position, with: table.keys[seat].share(position).key) == table.wall[position])
            }
        }
        // nobody has the keys to the wall, and nobody can ask for them
        #expect(hand.keys[hand.nextDraw] == [nil, nil, nil, nil])
        var game = table.game
        #expect(throws: Rejection("no such key wanted")) {
            try game.apply(.hand(1, seat: 1, .keys(table.shares([hand.nextDraw], of: 1))), from: "p1")
        }
    }

    // MARK: Cheating

    enum Trick: CaseIterable {
        case doubledTile, brokenCard, twistedCard, swappedAfterwards, wrongFingerprint, wrongSeed
    }

    /// What a seat does instead of dealing honestly.
    private func cheat(_ trick: Trick, _ event: HandEvent) -> HandEvent {
        switch (trick, event) {
        case (.doubledTile, .shuffled(var deck)):
            deck[100] = deck[101]
            return .shuffled(deck)
        case (.brokenCard, .shuffled(var deck)):
            deck[100] = Card(rawValue: Data(count: 32))
            return .shuffled(deck)
        case (.twistedCard, .shuffled(var deck)):
            // not on the curve, so the next player cannot take their encryption off again
            deck[100] = Card(rawValue: Data([2] + [UInt8](repeating: 0, count: 31)))
            return .shuffled(deck)
        case (.swappedAfterwards, .locked(var deck, let fingerprints)):
            deck.swapAt(100, 101)
            return .locked(deck, fingerprints: fingerprints)
        case (.wrongFingerprint, .locked(let deck, var fingerprints)):
            fingerprints[100] = fingerprints[101]
            return .locked(deck, fingerprints: fingerprints)
        case (.wrongSeed, .audit):
            return .audit(seed: Data(count: 32))
        default: return event
        }
    }

    private func result(of trick: Trick?, by cheater: Int, winners: [Int]) throws -> (GameState, HandOutcome) {
        func change(_ seat: Int, _ event: HandEvent) -> HandEvent {
            if let trick, seat == cheater { cheat(trick, event) } else { event }
        }
        var table = try TestTable(HandTests.tripleRon, cheat: change)
        try table.discard(0, "5m")
        for seat in winners { try table.ron(seat) }
        try table.pass()
        #expect(table.hand.step == .audit)
        for seat in [2, 0, 3, 1] { try table.send(seat, change(seat, .audit(seed: table.keys[seat].seed))) }
        return (table.game, table.outcome)
    }

    @Test(arguments: Trick.allCases, 0..<4) func theCheaterIsFound(trick: Trick, cheater: Int) throws {
        let (game, outcome) = try result(of: trick, by: cheater, winners: [1, 2])
        let honest = try result(of: nil, by: cheater, winners: [1, 2]).1
        #expect(outcome.culprit == cheater && honest.culprit == nil)
        // a win of somebody else counts, and there is a penalty on top
        #expect(outcome.wins.map(\.seat) == [1, 2].filter { $0 != cheater })
        #expect(outcome.draw == nil && outcome.deltas.reduce(0, +) == 0 && game.scores.reduce(0, +) == 100_000)
        #expect(outcome.deltas[3] == (cheater == 3 ? -8000 : cheater == 0 ? 4000 : 2000))
    }

    @Test func aCheaterCannotWin() throws {
        let (game, outcome) = try result(of: .wrongSeed, by: 1, winners: [1])
        #expect(outcome.draw == .tampered && outcome.culprit == 1 && outcome.wins.isEmpty)
        #expect(game.scores == [29_000, 17_000, 27_000, 27_000])
    }

    @Test func leavingBeforeTheProofDoesNotHelp() throws {
        for (leaver, wins) in [(0, [1]), (1, [])] {
            var table = try TestTable(HandTests.tripleRon)
            try table.discard(0, "5m")
            try table.ron(1)
            try table.pass()
            let bot = Player(controller: "host", name: "", avatar: "rin", kind: .bot)
            try table.game.apply(.replace(seat: leaver, bot), from: "host")
            #expect(table.outcome.wins.map(\.seat) == wins)
            #expect(table.outcome.draw == (wins.isEmpty ? .replaced : nil))
        }
    }

    @Test func aCardThatIsNoTileEndsTheHand() throws {
        // it lies in the hand of the last player, who tells the others
        var table = try TestTable(wall(HandTests.slow), cheat: { seat, event in
            guard seat == 2, case .shuffled(var deck) = event else { return event }
            deck[45] = Card(rawValue: Data(count: 32))
            return .shuffled(deck)
        })
        #expect(table.hand.decrypt(45, with: table.keys[3].share(45).key) == nil)
        #expect(throws: Rejection("proper tiles")) { try table.send(3, .spoiled(table.shares([44], of: 3))) }
        #expect(throws: Rejection("nothing to complain about")) { try table.send(0, .spoiled(table.shares([45], of: 0))) }
        try table.send(3, .spoiled(table.shares([45], of: 3)))
        #expect(table.hand.step == .audit)
        try table.audit()
        #expect(table.outcome.draw == .tampered && table.outcome.culprit == 2)
    }

    @Test func aSpoiledIndicatorEndsTheHandAtOnce() throws {
        var table = try TestTable(wall(HandTests.slow), cheat: { seat, event in
            guard seat == 0, case .shuffled(var deck) = event else { return event }
            deck[Wall.doraIndicators] = deck[0]
            return .shuffled(deck)
        })
        // the dealer has the same tile, and discards it
        #expect(table.hand.step == .turn)
        try table.send(0, .discard(table.shares([0], of: 0)[0], riichi: false))
        #expect(table.hand.step == .audit)
        try table.audit()
        #expect(table.outcome.draw == .tampered && table.outcome.culprit == 0)
    }

    /// The devices notice by themselves that something is wrong with their tiles.
    @Test(arguments: [false, true]) @EngineActor func aGameDoesNotHangOnASpoiledTile(isDoubled: Bool) async throws {
        let bus = CheatingBus { deck in
            // in the hand of the player, and as the indicator
            deck[3] = isDoubled ? deck[Wall.doraIndicators] : Card(rawValue: Data(count: 32))
        }
        let human = HumanPlayer(discardsAlone: { false }, changed: {})
        let game = Game(state: GameState(host: "local"), peer: "local", bus: bus, pace: { .zero }) { player in
            player.kind == .human ? human as any Decider : BotPlayer(level: .easy, pace: { .zero })
        }
        let players = (0..<4).map { Player(controller: "local", name: "", avatar: "rin", kind: $0 == 0 ? .human : .bot) }
        game.post(.start(players, TestApp.rules))
        try await until("the result") { game.state.hand?.outcome != nil }
        let outcome = game.state.hand!.outcome!
        #expect(outcome.draw == .tampered && outcome.culprit == 3)
        #expect(game.rejections == [])
        game.close()
    }
}

/// The last seat changes the deck while shuffling.
@EngineActor
private final class CheatingBus: GameBus {
    private let bus = LocalBus(peer: "local")
    private let change: (inout [Card]) -> Void

    init(_ change: @escaping (inout [Card]) -> Void) { self.change = change }

    var receive: (GameEvent, String) -> Void {
        get { bus.receive }
        set { bus.receive = newValue }
    }

    func send(_ event: GameEvent) {
        guard case .hand(let hand, seat: 3, .shuffled(var deck)) = event else { return bus.send(event) }
        change(&deck)
        bus.send(.hand(hand, seat: 3, .shuffled(deck)))
    }

    func close() { bus.close() }
}
