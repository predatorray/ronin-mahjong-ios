import Testing
@testable import MahjongEngine

/// Hands from the deal to the result, with emphasis on what rarely happens.
struct HandTests {
    /// Far from anything.
    static let slow = ["147m258p369s1234z", "147m258p369s1234z", "147m258p369s1234z", "258m147p369s5677z"]
    /// The three others wait for the 5m that the dealer draws.
    static let tripleRon = wall(
        ["189m258p369s1234z", "46m234567p34588s", "46m345678p67822s", "46m34577p234678s"], draws: "5m")

    // MARK: Wins

    @Test func twoPlayersCanWinOnOneTile() throws {
        var table = try TestTable(HandTests.tripleRon) {
            $0.honba = 1
            $0.riichiSticks = 2
        }
        try table.discard(0, "5m")
        try table.ron(2)
        try table.ron(1)
        try table.pass()
        try table.audit()
        // the one who sits next to the discarder comes first and gets the counters and the sticks
        #expect(table.outcome.wins.map(\.seat) == [1, 2])
        let values = table.outcome.wins.map {
            Payment(basePoints: $0.score.basePoints, winnerIsDealer: false, isTsumo: false).total
        }
        #expect(table.outcome.wins.map(\.points) == [values[0] + 300, values[1]])
        #expect(table.outcome.deltas[1] == table.outcome.wins[0].points + 2000)
        #expect(table.outcome.deltas[3] == 0)
        #expect(table.game.scores.reduce(0, +) == 102_000)
        #expect(table.game.riichiSticks == 0)
    }

    @Test func threePlayersCannot() throws {
        var table = try TestTable(HandTests.tripleRon)
        try table.discard(0, "5m")
        for seat in 1...3 { try table.ron(seat) }
        try table.audit()
        #expect(table.outcome.draw == .sanchahou && table.outcome.deltas == [0, 0, 0, 0])
        try table.ready()
        // the dealer stays
        #expect(table.game.kyoku == 1 && table.game.honba == 1)
    }

    @Test(arguments: [(false, true, 3), (false, false, 1)])
    func unlessTheRulesSaySo(abort: Bool, double: Bool, winners: Int) throws {
        var rules = RuleConfig()
        rules.tripleRonAbort = abort
        rules.doubleRon = double
        var table = try TestTable(HandTests.tripleRon, rules: rules)
        try table.discard(0, "5m")
        for seat in 1...3 { try table.ron(seat) }
        try table.audit()
        #expect(table.outcome.wins.map(\.seat) == Array(1...winners))
    }

    @Test func callsThatHaveLostAreNotOffered() throws {
        // the second player can chi the 5m of the first one, the third one has a pair and the fourth one waits for it
        var table = try TestTable(wall(
            ["189m258p369s1234z", "46m19p2589s12347z", "55m147p147s56677z", "46m34577p234678s"], draws: "5m"))
        func offers(_ seat: Int) -> [String] {
            let options = table.game.callOptions(seat, table.held(seat))!
            return [("ron", options.ron), ("pon", !options.pon.isEmpty), ("chi", !options.chi.isEmpty)].filter(\.1).map(\.0)
        }
        try table.discard(0, "5m")
        #expect([1, 2, 3].map(offers) == [["chi"], ["pon"], ["ron"]])
        var first = table
        try table.send(2, .answer(.pon, hand: nil))
        #expect([1, 3].map(offers) == [[], ["ron"]])
        try first.ron(3)
        table = first
        #expect([1, 2].map(offers) == [[], []])
    }

    @Test(arguments: [(true, true, true), (false, true, true), (false, false, false)])
    func aRonAfterAnotherOne(double: Bool, abort: Bool, isOffered: Bool) throws {
        var rules = RuleConfig()
        rules.doubleRon = double
        rules.tripleRonAbort = abort
        var table = try TestTable(HandTests.tripleRon, rules: rules)
        try table.discard(0, "5m")
        try table.ron(2)
        #expect(table.game.callOptions(3, table.held(3))!.ron == isOffered)
        // sits before the winner
        #expect(table.game.callOptions(1, table.held(1))!.ron)
        try table.send(1, .answer(.pass, hand: nil))
        // three can no longer win
        #expect(table.game.callOptions(3, table.held(3))!.ron == double)
    }

    @Test func aRonNeedsAYaku() throws {
        // 4z completes the hand, but it is open and worth nothing
        var table = try TestTable(wall(
            ["147m258p369s1234z", "123m99m45p9p789s44z", "147m258p369s1234z", "258m147p369s5677z"], draws: "3p"))
        try table.discard(0, "3p")
        try table.call(1, .chi, "45p")
        try table.play(1, "9p")
        try table.playDrawn(2, 3)
        try table.discard(0, "4z")
        #expect(table.hand.waits(of: table.held(1).map(\.tile), 1) == kinds("9m4z"))
        try table.ron(1)
        #expect(table.hand.window?.answers[1] == .pass)
    }

    @Test func whoeverPassesIsFuritenUntilTheNextDiscard() throws {
        var table = try TestTable(wall(
            ["189m258p369s1234z", "46m234567p34588s", "147m258p147s1234z", "258m147p369s5677z"], draws: "5m9p5m"))
        try table.play(0, "5m")
        let own = table.held(1).filter { $0.position != table.hand.drawn }.map(\.tile)
        #expect(table.hand.isFuriten(1, own))
        try table.play(1, "9p")
        #expect(!table.hand.isFuriten(1, own))
        try table.discard(2, "5m")
        try table.ron(1)
        try table.pass()
        #expect(table.hand.step == .audit)
    }

    @Test(arguments: [true, false]) func riichiIsOnlyPaidIfNobodyWinsOnTheDiscard(isWon: Bool) throws {
        var table = try TestTable(wall(
            ["123m456p789s1122z", "46m345678p67822s", "147m258p369s1234z", "258m147p369s5677z"], draws: "5m"))
        try table.discard(0, "5m", riichi: true)
        if isWon { try table.ron(1) }
        try table.pass()
        #expect(table.game.riichiSticks == (isWon ? 0 : 1))
        #expect(table.game.scores[0] == (isWon ? 25_000 : 24_000))
    }

    @Test func aKanCanBeRobbed() throws {
        // the player waits for 3s-6s, and 3s goes from the pon into a kan
        var table = try TestTable(wall(
            ["147m258p1239s123z", "333s147m258p1234z", "234m345p45s67822p", "258m147p699s5677z"], draws: "9s"))
        try table.discard(0, "3s")
        try table.call(1, .pon, "33s")
        try table.play(1, "1m")
        try table.playDrawn(2, 3, 0)
        try table.send(1, .kakan(table.revealed(table.positions("3s", of: 1))[0]))
        try table.ron(2)
        try table.pass()
        try table.audit()
        #expect(table.outcome.wins.first?.score.entries.map(\.yaku) == [.chankan, .tanyao, .pinfu])
        #expect(table.outcome.wins.first?.from == 1)
    }

    @Test(arguments: [true, false]) func whoeverCompletesTheThirdDragonPays(isTsumo: Bool) throws {
        var table = try TestTable(wall(
            ["147m258p147s5z123z", "234m1498s556677z", "159m258p369s6z234z", "159m147p369s7z234z"],
            draws: "1p2p3p4p1p2p" + (isTsumo ? "3p8s" : "8s")))
        for (seat, dragon, discard) in [(0, "5z", "1s"), (2, "6z", "4s"), (3, "7z", "9s")] {
            while table.hand.turn != seat { try table.playDrawn(table.hand.turn) }
            try table.discard(seat, dragon)
            try table.call(1, .pon, dragon + dragon)
            try table.play(1, discard)
        }
        try table.playDrawn(2, 3)
        if isTsumo {
            try table.playDrawn(0)
            try table.tsumo(1)
        } else {
            try table.discard(0, "8s")
            try table.ron(1)
            try table.pass()
        }
        try table.audit()
        #expect(table.outcome.wins[0].liable == 3)
        #expect(table.outcome.deltas == (isTsumo ? [0, 32_000, 0, -32_000] : [-16_000, 32_000, 0, -16_000]))
    }

    // MARK: Draws

    @Test func fourEqualWindsAbortTheHand() throws {
        var table = try TestTable(wall(
            ["147m258p369s1235z", "147m258p369s1235z", "147m258p369s1235z", "258m147p369s1677z"]))
        for seat in 0..<4 { try table.play(seat, "1z") }
        try table.audit()
        #expect(table.outcome.draw == .suufon)
    }

    @Test func nineTerminalsAbortTheHand() throws {
        var table = try TestTable(wall(["19m19p19s123z2345m"] + HandTests.slow[1...]))
        #expect(table.game.turnOptions(0, table.held(0))?.kyuushu == true)
        try table.send(0, .kyuushu(table.revealed(table.hand.seats[0].tiles)))
        try table.audit()
        #expect(table.outcome.draw == .kyuushu)
    }

    @Test func fourRiichiAbortTheHand() throws {
        var table = try TestTable(wall(
            ["123m456p789s1122z", "123m456p789s3344z", "789m123p456s5566z", "456m789p123s77z11p"], draws: "9m9m1m9m"))
        try table.play(0, "9m", riichi: true)
        try table.play(1, "9m", riichi: true)
        try table.play(2, "1m", riichi: true)
        try table.play(3, "9m", riichi: true)
        #expect(table.game.riichiSticks == 4)
        try table.audit()
        #expect(table.outcome.draw == .suucha)
        // the sticks stay for the next winner
        #expect(table.game.riichiSticks == 4 && table.game.scores == [24_000, 24_000, 24_000, 24_000])
    }

    @Test func fourKansOfSeveralPlayersAbortTheHand() throws {
        var table = try TestTable(wall(
            ["1111m2222p3s1234z", "3333m4444p5s1234z", "679m159p159s1234z", "258m158p369s5677z"], draws: "9s9s",
            kanDraws: "8s8s7s7s"))
        try table.ankan(0, "1111m")
        try table.pass()
        try table.ankan(0, "2222p")
        try table.pass()
        try table.play(0, "3s")
        try table.ankan(1, "3333m")
        try table.pass()
        #expect(table.hand.doraIndicators.count == 4 && table.hand.tilesLeft == 65)
        try table.ankan(1, "4444p")
        try table.pass()
        try table.play(1, "5s")
        try table.audit()
        #expect(table.outcome.draw == .suukaikan)
        #expect(table.outcome.uraIndicators.count == 5)
    }

    /// The dealer discards nothing but terminals and honors until the wall is used up.
    @Test(arguments: [false, true]) func terminalDiscardsPayAMangan(isLastCalled: Bool) throws {
        let hands = ["19m19p19s1234567z", "77z", "", ""]
        var table = try TestTable(wall(hands, draws: "1m234m9p234p9s234s1s234m9m"))
        while table.hand.step == .turn {
            guard table.hand.turn == 0 else {
                try table.playDrawn(table.hand.turn)
                continue
            }
            let discard = table.held(0).map(\.tile).filter { Kind.isTerminalOrHonor(Tile.kind($0)) }.min()!
            if isLastCalled, table.hand.tilesLeft == 1 {
                try table.discard(0, "7z")
                try table.call(1, .pon, "77z")
                try table.play(1, Kind.name(Tile.kind(table.held(1)[0].tile)))
            } else {
                try table.play(0, Kind.name(Tile.kind(discard)))
            }
        }
        #expect(table.hand.step == .tenpai)
        for seat in 0..<4 { try table.send(seat, .tenpai(nil)) }
        try table.audit()
        #expect(table.outcome.draw == .exhaustive)
        #expect(table.outcome.nagashi == (isLastCalled ? [] : [0]))
        #expect(table.outcome.deltas == (isLastCalled ? [0, 0, 0, 0] : [12_000, -4000, -4000, -4000]))
    }

    // MARK: What is not allowed

    @Test func aCalledTileCannotBeSwapped() throws {
        var table = try TestTable(wall(["3m258p369s123456z", "456m12p2588s1234z", "147m258p147s1237z", "258m147p369s5677z"], draws: "9p"))
        try table.discard(0, "3m")
        try table.call(1, .chi, "45m")
        #expect(table.hand.forbidden == kinds("36m"))
        #expect(throws: Rejection("may not be discarded after this call")) { try table.discard(1, "6m") }
        try table.play(1, "1p")
    }

    @Test func anOpenHandCannotDeclareRiichi() throws {
        var table = try TestTable(wall(["3m258p369s123456z", "45m123p789s11234z", "147m258p147s1237z", "258m147p369s5677z"], draws: "9p"))
        try table.discard(0, "3m")
        try table.call(1, .chi, "45m")
        #expect(throws: Rejection("the hand is open")) { try table.discard(1, "2z", riichi: true) }
    }

    @Test func onlyTheOwnTilesCanBePlayed() throws {
        var table = try TestTable(wall(HandTests.slow))
        let tile = table.revealed(table.positions("1m", of: 0))[0]
        #expect(throws: Rejection("not the player's seat")) {
            try table.send(0, .discard(tile, riichi: false), from: "p1")
        }
        #expect(throws: Rejection("not the player's turn")) { try table.discard(1, "1m") }
        #expect(throws: Rejection("not in the hand")) {
            try table.send(0, .discard(table.revealed([20])[0], riichi: false))
        }
    }

    @Test func aTileCannotBePassedOffAsAnother() throws {
        var table = try TestTable(wall(HandTests.slow))
        let position = table.positions("1m", of: 0)[0]
        // the keys to another tile
        let keys = table.revealed(table.positions("9s", of: 0))[0].keys
        #expect(throws: Rejection("wrong keys")) {
            try table.send(0, .discard(RevealedTile(position: position, keys: keys), riichi: false))
        }
        // one key made up
        var tile = table.revealed([position])[0]
        tile.keys[2].exponent = tile.keys[1].exponent
        #expect(throws: Rejection("wrong keys")) { try table.send(0, .discard(tile, riichi: false)) }
    }

    @Test func aChangedDeckIsNoticedAfterTheHand() throws {
        // the last player to shuffle puts a tile in twice
        var table = try TestTable(wall(
            ["189m258p369s1234z", "46m234567p34588s", "147m258p369s1234z", "258m147p369s5677z"], draws: "5m"
        ), deck: { deck in
            var deck = deck
            deck[100] = deck[101]
            return deck
        })
        try table.discard(0, "5m")
        try table.ron(1)
        try table.pass()
        try table.audit()
        #expect(table.outcome.draw == .tampered && table.outcome.wins.isEmpty)
        #expect(table.game.scores == [25_000, 25_000, 25_000, 25_000])
    }

    // MARK: From hand to hand

    /// Ends hands without playing them.
    private func game(after endings: [(winner: Int?, deltas: [Int])], rules: RuleConfig = RuleConfig()) throws -> GameState {
        var game = GameState(host: "host")
        let players = (0..<4).map { Player(controller: "host", name: "\($0)", avatar: "rin", kind: .bot) }
        try game.apply(.start(players, rules, primeBits: 16), from: "host")
        for ending in endings {
            #expect(game.phase == .playing)
            var outcome = HandOutcome(roundWind: game.roundWind, kyoku: game.kyoku, honba: game.honba)
            if let winner = ending.winner {
                let score = Score(entries: [], han: 1, fu: 30, basePoints: 240)
                outcome.wins = [.init(seat: winner, score: score, hand: [], winningTile: 0, points: 0)]
            } else {
                outcome.draw = .exhaustive
            }
            for seat in 0..<4 { game.scores[seat] += ending.deltas[seat] }
            game.hand!.outcome = outcome
            game.advance()
        }
        return game
    }

    @Test func theDealerStaysAfterAWin() throws {
        let game = try game(after: [(0, [0, 0, 0, 0]), (0, [0, 0, 0, 0]), (1, [0, 0, 0, 0])])
        #expect((game.roundWind, game.kyoku, game.honba, game.hand!.dealer) == (0, 2, 0, 1))
        let drawn = try self.game(after: [(nil, [0, 0, 0, 0])])
        #expect((drawn.kyoku, drawn.honba) == (2, 1))
    }

    @Test func aGameEndsWhenSomebodyHasNoPoints() throws {
        let game = try game(after: [(1, [-25_100, 25_100, 0, 0])])
        #expect(game.phase == .ended)
        #expect(game.final?.map(\.seat) == [1, 2, 3, 0])
        #expect(game.final?.map(\.points) == [55.1, 0, -10, -45.1])
    }

    @Test func aShortGameGoesOnUntilSomebodyHasEnough() throws {
        var rules = RuleConfig()
        rules.length = .east
        let nothing = (winner: Int?.none, deltas: [0, 0, 0, 0])
        #expect(try game(after: [nothing, nothing, nothing, nothing], rules: rules).roundWind == 1)
        #expect(try game(after: [nothing, nothing, nothing, nothing, (2, [-5000, 0, 5000, 0])], rules: rules).phase == .ended)
        #expect(try game(after: [nothing, nothing, nothing, (0, [5000, -5000, 0, 0])], rules: rules).phase == .ended)
    }
}
