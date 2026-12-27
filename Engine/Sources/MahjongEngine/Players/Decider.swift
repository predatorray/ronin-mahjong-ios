/// Plays for a seat: a bot, a language model, or the person at this device. A decision that is not
/// needed any more is cancelled together with its task.
@EngineActor
protocol Decider: AnyObject {
    func decide(_ options: TurnOptions, seat: Int, in game: GameState) async -> TurnAction
    /// Only asked when there is more to do than pass.
    func decide(_ options: CallOptions, seat: Int, in game: GameState) async -> CallAction
    /// Somebody else has answered, and this is what can still be called.
    func update(_ options: CallOptions)
}

extension Decider {
    func update(_ options: CallOptions) {}
}

/// Takes as long as a player who thinks for `average` on average, so that people can follow the game.
/// Nobody is faster than a second, unless the average is zero.
func think(_ average: Duration) async {
    guard average > .zero else { return }
    try? await Task.sleep(for: max(.seconds(1), average * .random(in: 0.6...1.4)))
}

@EngineActor
final class BotPlayer: Decider {
    private let bot: Bot
    private let pace: () -> Duration

    /// - Parameter pace: the average time to think, asked for every decision.
    init(level: BotLevel, pace: @escaping () -> Duration) {
        bot = Bot(level: level)
        self.pace = pace
    }

    func decide(_ options: TurnOptions, seat: Int, in game: GameState) async -> TurnAction {
        await think(pace())
        return bot.choose(options, seat, in: game)
    }

    func decide(_ options: CallOptions, seat: Int, in game: GameState) async -> CallAction {
        await think(pace())
        return bot.choose(options, seat, in: game)
    }
}
