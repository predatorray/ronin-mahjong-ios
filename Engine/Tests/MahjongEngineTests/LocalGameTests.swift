import Foundation
import Testing
@testable import MahjongEngine

/// Games against bots, as the app plays them.
@EngineActor
struct LocalGameTests {
    /// Nobody can end the hand within the first turns.
    private let slowWall = wall(HandTests.slow)
    private let storage = FileManager.default.temporaryDirectory.appending(path: "\(UUID()).json")

    @Test func aGameGoesFromTheLobbyIntoTheSecondHand() async throws {
        let app = TestApp()
        app.send(.local)
        try await until("the lobby") { app.snapshot?.lobby?.canStart == true }
        let seats = app.snapshot!.lobby!.seats
        #expect(seats[0] == PlayerState(name: "Tester", avatar: "yuki", kind: .human, isMe: true))
        // bots never look like the player, and have names in the language of the app
        #expect(seats[1...].map { $0?.avatar } == ["sakura", "rin", "akane"])
        #expect(seats[1]?.name == "小櫻")

        app.send(.setBotLevel(.hard))
        var rules = TestApp.rules
        rules.length = .east
        app.send(.setRules(rules))
        app.send(.start)
        try await app.play(until: "the result") { app.table?.result != nil }
        #expect(app.snapshot?.rules.length == .east)
        #expect(app.table?.seats[3].player.botLevel == .hard)

        for table in app.snapshots.compactMap(\.table) where table.result == nil {
            // the tiles of others never reach the app before the hand is over
            #expect(table.seats[1...].allSatisfy { seat in (seat.hand + [seat.drawn].compactMap { $0 }).allSatisfy { $0.t == nil } })
        }
        let result = app.table!.result!
        #expect(result.waitingForMe)
        #expect(result.scoresAfter.reduce(0, +) + app.table!.riichiSticks * 1000 == 100_000)
        #expect(app.session.game!.rejections == [])
        app.send(.ready)
        try await until("the second hand") { app.table?.hand == 2 }
        app.send(.leave)
        try await until("the end") { app.updates.last?.snapshot == nil }
    }

    @Test func aHandCanBeContinuedAfterTheAppWasClosed() async throws {
        let app = TestApp(storage: storage)
        try await app.startLocal(walls: [1: slowWall])
        try await app.play(until: "the fifth turn") {
            app.table!.seats[0].discards.count >= 4 && app.table!.prompt?.kind == .turn
        }
        let before = app.table!
        app.send(.suspend)

        let again = TestApp(storage: storage)
        try await until("the saved game") { again.updates.last?.saved == SavedGame(mode: .local) }
        again.send(.resume)
        try await until("the question") { again.table?.prompt != nil }
        #expect(again.table!.seats == before.seats)
        #expect(again.snapshot!.calls == [])
        try await again.play(until: "the result") { again.table!.result != nil }
        #expect(again.session.game!.rejections == [])
        again.send(.leave)
        try await until("the end") { again.updates.last == EngineUpdate() }
        #expect(!FileManager.default.fileExists(atPath: storage.path))
    }

    @Test func thePlayerCanGoHomeAndComeBack() async throws {
        let app = TestApp(storage: storage)
        try await app.startLocal(walls: [1: slowWall])
        try await app.play(until: "the third turn") {
            app.table!.seats[0].discards.count >= 2 && app.table!.prompt?.kind == .turn
        }
        let before = app.table!
        app.send(.pause)
        try await until("the home page") { app.updates.last == EngineUpdate(snapshot: nil, saved: SavedGame(mode: .local)) }
        app.send(.resume)
        try await until("the question") { app.table?.prompt != nil }
        #expect(app.table!.seats == before.seats)
        app.send(.leave)
    }

    @Test func aLateTapDoesNotAnswerTheNextQuestion() async throws {
        let app = TestApp()
        try await app.startLocal(walls: [1: slowWall])
        let first = app.table!.prompt!
        app.play()
        try await app.play(until: "the next turn") { app.table!.prompt?.kind == .turn && app.table!.prompt!.id != first.id }
        let prompt = app.table!.prompt!
        app.send(.act(prompt: first.id, .discard(index: prompt.discards[0], riichi: false)))
        // and neither does one that is not allowed
        app.send(.act(prompt: prompt.id, .tsumo))
        try await Task.sleep(for: .milliseconds(30))
        #expect(app.table!.prompt == prompt)
        app.send(.leave)
    }

    @Test func theTableTellsWhatTheHandWaitsFor() async throws {
        let app = TestApp()
        try await app.startLocal(walls: [1: wall(
            ["123m456p789s1122z", "147m258p369s1234z", "147m258p369s1234z", "258m147p369s3456z"], draws: "9m")])
        let drawn = app.table!.seats[0].drawn!
        let prompt = app.table!.prompt!
        #expect(Tile.kind(drawn.t!) == kind("9m"))
        #expect(prompt.riichi.contains(drawn.i))
        #expect(prompt.waitsAfter[drawn.i] == [Wait(kind: kind("1z"), left: 2), Wait(kind: kind("2z"), left: 2)])
        app.send(.act(prompt: prompt.id, .discard(index: drawn.i, riichi: true)))
        try await until("the call") { app.snapshot!.calls.first?.line == .riichi && app.snapshot!.calls[0].seat == 0 }
        try await until("the waits") { app.table!.waits.count == 2 }
        app.send(.leave)
    }

    @Test func nobodySeesWhoCanCallATile() async throws {
        let app = TestApp()
        // the player has pairs of all winds, and the bots get rid of theirs early
        try await app.startLocal(walls: [1: wall(
            ["1122334455667z", "147m258p369s1234z", "147m258p369s1234z", "258m147p369s5567z"])])
        var questions = 0
        try await app.play(until: "a call and the next turn") {
            if app.table!.prompt?.kind == .call { questions += 1 }
            return questions > 0 && app.table!.prompt?.kind == .turn || app.table!.result != nil
        }
        let tables = app.snapshots.compactMap(\.table).filter { $0.step == .calls }
        #expect(questions > 0 && !tables.isEmpty)
        for table in tables {
            // only the player whose tile it is, also on the device of somebody who can call it
            let active = table.seats.filter(\.active)
            #expect(active.count == 1)
            if let prompt = table.prompt { #expect(active[0].discards.last!.t == prompt.tile) }
        }
        app.send(.leave)
    }

    @Test(arguments: [
        (2, "258m147p369s3456z"),
        (3, "46m34577p234678s"),  // aborts the hand
    ])
    func winsOnOneTileAreCalledOneByOne(winners: Int, last: String) async throws {
        let app = TestApp()
        try await app.startLocal(walls: [1: wall(
            ["189m258p369s1234z", "46m234567p34588s", "46m345678p67822s", last], draws: "5m")])
        let start = app.snapshots.count
        app.play()
        try await until("the result") { app.table!.result != nil && app.snapshot!.calls.isEmpty }
        let shown = app.snapshots[start...].map(\.calls)
        let calls = shown[shown.firstIndex { !$0.isEmpty }!..<shown.endIndex - 1]
        // never two at once, and no gap in which the app would open the result
        #expect(calls.allSatisfy { $0.count == 1 && $0[0].line == .ron })
        #expect(Set(calls.joined().map(\.id)).count == winners)
        #expect(Set(calls.joined().map(\.seat)) == Set(1...winners))
        let result = app.table!.result!
        #expect(winners == 2 ? result.wins.map(\.seat) == [1, 2] : result.draw == .sanchahou)
        app.send(.leave)
    }

    @Test func whoeverIsReadyAfterRiichiDiscardsAlone() async throws {
        let app = TestApp()
        try await app.startLocal(walls: [1: wall(
            ["123m456p789s1122z", "147m258p369s1234z", "147m258p369s1234z", "258m147p369s3456z"], draws: "9m3m3p3s4m")])
        let prompt = app.table!.prompt!
        app.send(.act(prompt: prompt.id, .discard(index: app.table!.seats[0].drawn!.i, riichi: true)))
        try await until("the second discard") { app.table!.seats[0].discards.count == 2 || app.table!.result != nil }
        #expect(app.table!.seats[0].discards.count == 2)
        app.send(.leave)
    }
}

/// Discards what it draws, and calls pon after a moment.
@EngineActor
private final class PonPlayer: Decider {
    func decide(_ options: TurnOptions, seat: Int, in game: GameState) async -> TurnAction { options.fallback }

    func decide(_ options: CallOptions, seat: Int, in game: GameState) async -> CallAction {
        try? await Task.sleep(for: .milliseconds(100))
        return options.pon.first.map(CallAction.pon) ?? .pass
    }
}

@EngineActor
struct LostCallTests {
    @Test func nobodyWaitsForACallThatHasLost() async throws {
        let human = HumanPlayer(discardsAlone: { false }, changed: {})
        let game = Game(state: GameState(host: "local"), peer: "local", bus: LocalBus(peer: "local"), pace: { .zero }) { player in
            player.kind == .human ? human as any Decider : PonPlayer()
        }
        // the last player discards the 5m: we could chi it, but the one across has a pair
        game.riggedWalls = [1: wall(
            ["46m19p2589s12347z", "147m258p369s1234z", "55m147p147s56677z", "19m28p369s123456z"], draws: "9m9m9p5m")]
        let players = (0..<4).map {
            Player(controller: "local", name: "", avatar: "rin", kind: $0 == 0 ? .human : .bot)
        }
        game.post(GameEvent.start(players, TestApp.rules, primeBits: 16))
        try await until("the first turn") { human.question != nil }
        guard case .turn(let options) = human.question!.choice else { return #expect(Bool(false)) }
        human.answer(human.question!.id, .discard(index: options.drawn!, riichi: false))
        try await until("the offer") {
            if case .call(let options) = human.question?.choice { options.chi.count == 1 && options.pon.isEmpty } else { false }
        }
        // the question goes away without an answer
        try await until("the pon") { !game.state.hand!.seats[2].melds.isEmpty }
        #expect(human.question == nil)
        #expect(game.state.hand!.seats[0].melds.isEmpty)
        #expect(game.rejections == [])
        game.close()
    }

    @Test func whatIsLeftCanStillBeCalled() async throws {
        let human = HumanPlayer(discardsAlone: { false }, changed: {})
        var options = CallOptions(hand: [], tile: 0, from: 3, ron: true, chi: [[1, 2]])
        let action = Task { [options] in await human.decide(options, seat: 0, in: GameState(host: "local")) }
        try await until("the question") { human.question != nil }
        let id = human.question!.id
        options.chi = []
        human.update(options)
        #expect(human.question!.id == id && human.question!.choice == .call(options))
        // tapped too late
        human.answer(id, .option(Prompt.Option(action: .chi, indices: [1, 2], tiles: [])))
        human.answer(id, .ron)
        #expect(await action.value == .ron)
    }
}

struct MeldTests {
    private func look(_ meld: DeclaredMeld) -> String {
        Meld(meld, of: 0).tiles.map { tile in
            "\(tile.t)" + (tile.sideways ? "-" : "") + (tile.stacked ? "^" : "") + (tile.faceDown ? "x" : "")
        }.joined(separator: " ")
    }

    @Test(arguments: [(3, "2- 0 1"), (2, "0 2- 1"), (1, "0 1 2-")])
    func theCalledTilePointsAtThePlayerItCameFrom(from: Int, expected: String) {
        #expect(look(DeclaredMeld(kind: .pon, positions: [10, 11, 60], tiles: [0, 1, 2], calledTile: 2, from: from)) == expected)
    }

    @Test func anAddedTileIsStackedAndAClosedKanHasClosedEnds() {
        let kakan = DeclaredMeld(
            kind: .kakan, positions: [10, 11, 60, 70], tiles: [0, 1, 2, 3], calledTile: 2, from: 2, addedTile: 3)
        #expect(look(kakan) == "0 2- 3-^ 1")
        #expect(look(DeclaredMeld(kind: .ankan, positions: [1, 2, 3, 4], tiles: [0, 1, 2, 3])) == "0x 1 2 3x")
    }
}
