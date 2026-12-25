import Foundation
import Testing
@testable import MahjongEngine

/// A model that answers as the test wants, and keeps the questions.
@EngineActor
final class TestModel: LanguageModel {
    private(set) var questions: [ModelQuestion] = []
    private(set) var cancelled = 0
    var answer: @EngineActor (ModelQuestion) async throws -> Int

    init(_ answer: @escaping @EngineActor (ModelQuestion) async throws -> Int) {
        self.answer = answer
    }

    func choose(_ question: ModelQuestion) async throws -> Int {
        questions.append(question)
        do {
            return try await answer(question)
        } catch {
            if Task.isCancelled { cancelled += 1 }
            throw error
        }
    }
}

@EngineActor
struct ModelQueueTests {
    private let question = ModelQuestion(instructions: "i", prompt: "p", choices: 3)

    @Test(arguments: [1, 3]) func aNumberIsAnAnswer(number: Int) async {
        let model = TestModel { _ in number }
        #expect(await ModelQueue(model: model).ask(question) == number - 1)
    }

    @Test(arguments: [0, 4]) func anotherNumberIsNone(number: Int) async {
        let model = TestModel { _ in number }
        #expect(await ModelQueue(model: model).ask(question) == nil)
    }

    @Test func aSlowModelIsGivenUp() async throws {
        let model = TestModel { _ in
            try await Task.sleep(for: .seconds(60))
            return 1
        }
        #expect(await ModelQueue(model: model, timeout: .milliseconds(20)).ask(question) == nil)
        try await until("the end of its work") { model.cancelled == 1 }
    }

    @Test func aModelThatKeepsFailingGetsARest() async throws {
        let model = TestModel { _ in throw CancellationError() }
        let queue = ModelQueue(model: model, rest: .milliseconds(200))
        for _ in 0..<5 { #expect(await queue.ask(question) == nil) }
        #expect(model.questions.count == 2)
        try await Task.sleep(for: .milliseconds(250))
        model.answer = { _ in 2 }
        #expect(await queue.ask(question) == 1)
        // after a success the next failure is a first one
        model.answer = { _ in throw CancellationError() }
        for _ in 0..<5 { #expect(await queue.ask(question) == nil) }
        #expect(model.questions.count == 5)
    }
}

struct AgentPromptTests {
    /// The table as the dealer sees it in the middle of a hand.
    private func prompt(_ hand: String, prepare: (inout HandState) -> Void = { _ in }) -> AgentPrompt {
        var game = GameState(host: "")
        game.scores = [24_000, 26_000, 25_000, 25_000]
        game.players = (0..<4).map { Player(controller: "", name: "\($0)", avatar: "rin", kind: .ai) }
        var state = HandState(number: 1, dealer: 0)
        state.nextDraw = 70
        state.doraCount = 1
        state.faces[Wall.doraIndicators] = tiles("1p")[0]
        prepare(&state)
        game.hand = state
        let held = tiles(hand).enumerated().map { HeldTile(position: $0, tile: $1) }
        return AgentPrompt(game: game, seat: 0, hand: held)
    }

    private func turn(_ prompt: AgentPrompt, riichi: [Int] = []) -> TurnOptions {
        TurnOptions(hand: prompt.hand, drawn: prompt.hand.count - 1, discards: prompt.hand.map(\.position), riichi: riichi)
    }

    private func labels(
        _ hand: String, _ tile: String, pon: [[Int]] = [], chi: [[Int]] = []
    ) -> [String] {
        let prompt = prompt(hand)
        let options = CallOptions(hand: prompt.hand, tile: tiles(tile)[0] + 1, from: 3, pon: pon, chi: chi)
        return prompt.choices(options).map(\.label)
    }

    @Test func discardsThatOnlyTakeTheHandApartAreLeftOut() {
        let prompt = prompt("123m456p789s12z55s9m")
        let choices = prompt.choices(turn(prompt))
        let discards = choices.map { choice in
            guard case .discard(let position, false) = choice.action else { return "" }
            return Kind.name(Tile.kind(prompt.hand[position].tile))
        }
        #expect(discards.sorted() == ["1z", "2z", "9m"])
        #expect(choices[0].label.contains(#/^Discard .*: 1 step from ready, \d+ useful tiles left$/#))
    }

    @Test func riichiComesFirst() {
        let prompt = prompt("123m456p789s1155s9m")
        let choice = prompt.choices(turn(prompt, riichi: [13]))[0]
        #expect(choice.action == .discard(13, riichi: true))
        #expect(choice.label.contains(#/^Declare riichi and discard 9m: ready, \d winning tiles left/#))
    }

    @Test func safeTilesAreOfferedAgainstTheRiichiOfAnother() {
        let prompt = prompt("147m258p369s1234z7s") { hand in
            hand.seats[2].riichi = .init(discard: 0, isDouble: false, isAccepted: true)
            hand.seats[2].discards = tiles("7s1z").enumerated().map {
                .init(position: 100 + $0, tile: $1, wasDrawn: false, isRiichi: $0 == 0)
            }
        }
        let options = turn(prompt)
        let choices = prompt.choices(options)
        #expect(choices.contains { $0.label.hasPrefix("Discard 7s") && $0.label.contains(", safe") })
        #expect(prompt.text(options, choices).contains("Opposite player: DECLARED RIICHI, discarded 7s, East"))
    }

    @Test func onlyCallsThatHelpAndLeaveAYakuAreOffered() {
        let pon = labels("55z234m456p78s11p9m", "5z", pon: [[0, 1]])
        #expect(pon.count == 2)
        #expect(pon[0].contains(#/^Pass: .* can still declare riichi$/#))
        #expect(pon[1] == "Call pon with White dragon, White dragon: ready, can win with value tiles")
        let chi = labels("23467m456p2288s3p", "5m", chi: [[3, 4]])
        #expect(chi.count == 2 && chi[1].contains("can win with all simples"))
        // this would only lose the chance of riichi
        #expect(labels("23m1199p456s789s1z", "1m", chi: [[0, 1]]).count == 1)
        #expect(labels("23467m456p2288s3p", "9m").count == 1)
    }

    @Test func theTableIsDescribedInFullButInFewWords() {
        let prompt = prompt("123m406p789s12z55s9m")
        let options = turn(prompt)
        let text = prompt.text(options, prompt.choices(options))
        #expect(text.contains("You are 4th with 24000 points. The best score is 26000."))
        #expect(text.contains("Dora: 2p, and every red 5."))
        #expect(text.contains("4p, red 5p, 6p"))
        #expect(text.contains("\n3. "))
        // the context window of the smallest model has 4096 tokens
        #expect((AgentPrompt.instructions("rin") + text).count < 4096)
        let call = CallOptions(hand: prompt.hand, tile: tiles("5z")[0], from: 3)
        #expect(prompt.text(call, prompt.choices(call)).contains("Left player discarded White dragon. You can call it."))
    }
}

@EngineActor
struct AgentGameTests {
    /// The player only discards what they draw. All others are agents.
    private func start(_ model: TestModel) async throws -> TestApp {
        let app = TestApp(model: model)
        app.send(.local)
        for (seat, avatar) in ["sakura", "rin", "akane"].enumerated() { app.send(.setAgent(index: seat + 1, avatar: avatar)) }
        try await until("the agents") { app.snapshot?.lobby?.seats[3]?.kind == .ai }
        #expect(app.snapshot!.lobby!.seats[2] == PlayerState(name: "凛 (AI)", avatar: "rin", kind: .ai, isMe: false))
        app.session.riggedWalls = [1: wall(HandTests.slow)]
        app.send(.start)
        return app
    }

    @Test func agentsOnlyMakeLegalMoves() async throws {
        var asked = 0
        let model = TestModel { question in
            asked += 1
            return 1 + asked % question.choices
        }
        let app = try await start(model)
        try await app.play(until: "the result") { app.table?.result != nil }
        #expect(model.questions.count > 10)
        #expect(Set(model.questions.map(\.instructions)).count == 3)
        for question in model.questions {
            #expect(question.choices > 1)
            #expect(question.prompt.matches(of: #/\n\d+\. /#).count == question.choices)
            #expect((question.instructions + question.prompt).count < 6000)
        }
        #expect(app.session.game!.rejections == [])
        app.send(.leave)
    }

    @Test func theChosenTileIsDiscarded() async throws {
        let model = TestModel { $0.choices }
        let app = try await start(model)
        try await app.play(until: "a discard") { app.table?.seats[1].discards.isEmpty == false }
        let question = model.questions.first { $0.instructions.contains("Sakura") && $0.prompt.contains("Discard") }!
        let choice = question.prompt.split(separator: "\n").first { $0.hasPrefix("\(question.choices). ") }!
        let kind = Tile.kind(app.table!.seats[1].discards[0].t)
        let honors = ["East", "South", "West", "North", "White dragon", "Green dragon", "Red dragon"]
        #expect(choice.contains(Kind.isHonor(kind) ? honors[kind - Kind.east] : Kind.name(kind)))
        app.send(.leave)
    }

    @Test func theGameGoesOnWithoutTheModel() async throws {
        let model = TestModel { _ in throw CancellationError() }
        let app = try await start(model)
        try await app.play(until: "the result") { app.table?.result != nil }
        #expect(model.questions.count <= 3)
        app.send(.leave)
    }

    @Test func aQuestionIsDroppedWhenThePlayerLeaves() async throws {
        let model = TestModel { _ in
            try await Task.sleep(for: .seconds(60))
            return 1
        }
        let app = try await start(model)
        try await app.play(until: "a question") { !model.questions.isEmpty }
        app.send(.leave)
        try await until("the end of its work") { model.cancelled == 1 }
    }
}

struct PaceTests {
    @Test func nobodyActsFasterThanASecond() async {
        let clock = ContinuousClock()
        #expect(await clock.measure { await think(.milliseconds(1)) } >= .seconds(1))
        #expect(await clock.measure { await think(.zero) } < .milliseconds(500))
    }

    @Test func aSlowerPaceTakesLonger() async {
        #expect(await ContinuousClock().measure { await think(.milliseconds(2500)) } >= .milliseconds(1500))
    }
}
