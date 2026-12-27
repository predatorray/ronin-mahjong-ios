import Foundation

/// What the player taps on the table.
public enum TableAction: Equatable, Sendable {
    case discard(index: Int, riichi: Bool)
    case tsumo, ron, pass, kyuushu
    case option(Prompt.Option)
}

/// The person at this device. Shows them what they can do, and waits until they choose or their time is
/// up.
@EngineActor
final class HumanPlayer: Decider {
    enum Choice: Equatable {
        case turn(TurnOptions)
        case call(CallOptions)
    }

    struct Question {
        /// Keeps a late tap from answering the next question.
        let id: Int
        var choice: Choice
        let deadline: Date?
    }

    private(set) var question: Question? {
        didSet { changed() }
    }
    private var answers: AsyncStream<TableAction>.Continuation?
    private static var lastID = 0

    private let discardsAlone: () -> Bool
    private let changed: () -> Void

    /// - Parameter discardsAlone: whether to discard for the player when there is no choice after riichi.
    init(discardsAlone: @escaping () -> Bool, changed: @escaping () -> Void) {
        self.discardsAlone = discardsAlone
        self.changed = changed
    }

    func answer(_ id: Int, _ action: TableAction) {
        guard question?.id == id else { return }
        answers?.yield(action)
    }

    func decide(_ options: TurnOptions, seat: Int, in game: GameState) async -> TurnAction {
        if options.discards.count == 1, !options.tsumo, options.ankan.isEmpty, !options.kyuushu, discardsAlone() {
            // long enough to see the tile
            try? await Task.sleep(for: .milliseconds(450))
            return .discard(options.discards[0])
        }
        return await ask(.turn(options), seconds: game.rules.turnSeconds) { action in
            TurnAction(action).flatMap { options.allows($0) ? $0 : nil }
        } ?? options.fallback
    }

    func decide(_ options: CallOptions, seat: Int, in game: GameState) async -> CallAction {
        await ask(.call(options), seconds: game.rules.callSeconds) { action in
            guard case .call(let left) = question?.choice, let action = CallAction(action), left.allows(action) else { return nil }
            return action
        } ?? .pass
    }

    func update(_ options: CallOptions) {
        guard case .call(let old) = question?.choice, old != options else { return }
        question!.choice = .call(options)
    }

    /// Returns nil when the time is up. 0 seconds mean that there is no limit.
    private func ask<Action>(_ choice: Choice, seconds: Int, _ read: (TableAction) -> Action?) async -> Action? {
        let (taps, continuation) = AsyncStream<TableAction>.makeStream()
        let limit = Duration.seconds(seconds)
        HumanPlayer.lastID += 1
        answers = continuation
        question = Question(
            id: HumanPlayer.lastID, choice: choice,
            deadline: seconds > 0 ? Date(timeIntervalSinceNow: Double(seconds)) : nil)
        let timer = Task {
            guard seconds > 0 else { return }
            try await Task.sleep(for: limit)
            continuation.finish()
        }
        defer {
            timer.cancel()
            answers = nil
            question = nil
        }
        for await tap in taps {
            if let action = read(tap) { return action }
        }
        return nil
    }
}

extension TurnAction {
    fileprivate init?(_ action: TableAction) {
        switch action {
        case .discard(let index, let riichi): self = .discard(index, riichi: riichi)
        case .tsumo: self = .tsumo
        case .kyuushu: self = .kyuushu
        case .option(let option) where option.action == .ankan: self = .ankan(option.indices)
        case .option(let option) where option.action == .kakan && option.indices.count == 1: self = .kakan(option.indices[0])
        default: return nil
        }
    }
}

extension CallAction {
    fileprivate init?(_ action: TableAction) {
        switch action {
        case .ron: self = .ron
        case .pass: self = .pass
        case .option(let option):
            switch option.action {
            case .pon: self = .pon(option.indices)
            case .chi: self = .chi(option.indices)
            case .kan: self = .kan(option.indices)
            case .ankan, .kakan: return nil
            }
        default: return nil
        }
    }
}
