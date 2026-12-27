/// A question to a language model.
public struct ModelQuestion: Equatable, Sendable {
    /// Who the model is and how to play. The same for every question of a player.
    public var instructions: String
    /// The table and the numbered choices.
    public var prompt: String
    /// The choices are numbered from 1 to this.
    public var choices: Int
}

/// The language model of the device, which plays for the AI agents.
public protocol LanguageModel: Sendable {
    /// The number of the best choice.
    func choose(_ question: ModelQuestion) async throws -> Int
}

/// Asks the model, and stops asking for a while when it does not answer.
@EngineActor
final class ModelQueue {
    private let model: any LanguageModel
    private let timeout: Duration
    private let rest: Duration
    private var failures = 0
    private var restsUntil = ContinuousClock.now

    /// - Parameter timeout: loading the model into memory for the first question takes some seconds.
    init(model: any LanguageModel, timeout: Duration = .seconds(20), rest: Duration = .seconds(60)) {
        self.model = model
        self.timeout = timeout
        self.rest = rest
    }

    /// The index of the choice, or nil if the model has none.
    func ask(_ question: ModelQuestion) async -> Int? {
        guard ContinuousClock.now >= restsUntil else { return nil }
        let number = await result(within: timeout) { [model] in try await model.choose(question) }
        if Task.isCancelled { return nil }
        guard let number, (1...question.choices).contains(number) else {
            failures += 1
            // do not make people wait for the next failures
            if failures >= 2 { restsUntil = .now + rest }
            return nil
        }
        failures = 0
        return number - 1
    }
}

/// A seat that a language model plays for. It only picks from a list of legal moves. What needs no
/// thought is not asked, and whenever the model has no answer a bot decides.
@EngineActor
final class AgentPlayer: Decider {
    private let model: ModelQueue
    private let avatar: String
    private let pace: () -> Duration
    private let bot = Bot(level: .hard)

    /// - Parameter pace: as for a bot. The model can take longer, but is never faster.
    init(model: ModelQueue, avatar: String, pace: @escaping () -> Duration) {
        self.model = model
        self.avatar = avatar
        self.pace = pace
    }

    func decide(_ options: TurnOptions, seat: Int, in game: GameState) async -> TurnAction {
        let average = pace()
        async let pause: Void = think(average)
        let action = await choose(options, seat, in: game)
        await pause
        return action
    }

    func decide(_ options: CallOptions, seat: Int, in game: GameState) async -> CallAction {
        let average = pace()
        async let pause: Void = think(average)
        let action = await choose(options, seat, in: game)
        await pause
        return action
    }

    private func choose(_ options: TurnOptions, _ seat: Int, in game: GameState) async -> TurnAction {
        if options.tsumo { return .tsumo }
        // after riichi there is hardly anything to decide
        if game.hand!.seats[seat].riichi == nil {
            let prompt = AgentPrompt(game: game, seat: seat, hand: options.hand)
            let choices = prompt.choices(options)
            if let action = await pick(choices, prompt.text(options, choices)) { return action }
        }
        return bot.choose(options, seat, in: game)
    }

    private func choose(_ options: CallOptions, _ seat: Int, in game: GameState) async -> CallAction {
        if options.ron { return .ron }
        let prompt = AgentPrompt(game: game, seat: seat, hand: options.hand)
        let choices = prompt.choices(options)
        return await pick(choices, prompt.text(options, choices)) ?? bot.choose(options, seat, in: game)
    }

    private func pick<Action>(_ choices: [AgentPrompt.Choice<Action>], _ prompt: String) async -> Action? {
        guard choices.count > 1 else { return choices.first?.action }
        let question = ModelQuestion(
            instructions: AgentPrompt.instructions(avatar), prompt: prompt, choices: choices.count)
        return await model.ask(question).map { choices[$0].action }
    }
}
