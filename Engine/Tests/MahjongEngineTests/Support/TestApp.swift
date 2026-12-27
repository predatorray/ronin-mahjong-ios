import Foundation
import Testing
@testable import MahjongEngine

/// Waits until something has happened. Fails if it does not.
@EngineActor
func until(
    _ what: String, within limit: Duration = .seconds(60), at location: SourceLocation = #_sourceLocation,
    _ condition: @EngineActor () -> Bool
) async throws {
    let end = ContinuousClock.now + limit
    while !condition() {
        guard ContinuousClock.now < end else {
            Issue.record("timed out waiting for \(what)", sourceLocation: location)
            throw CancellationError()
        }
        try await Task.sleep(for: .milliseconds(2))
    }
}

/// The app of a player, without its looks.
@EngineActor
final class TestApp {
    private(set) var updates: [EngineUpdate] = []
    private(set) var core: EngineCore!
    var settings = EngineSettings(
        name: "Tester", avatar: "yuki", botNames: ["sakura": "小櫻", "rin": "凛"], rules: TestApp.rules, botPace: .zero,
        autoRiichiDiscard: true)

    /// Without time limits.
    nonisolated static var rules: RuleConfig {
        var rules = RuleConfig()
        rules.turnSeconds = 0
        rules.callSeconds = 0
        return rules
    }

    init(
        name: String = "Tester", storage: URL? = nil, finder: any RoomFinder = NoRooms(), model: any LanguageModel = NoModel()
    ) {
        settings.name = name
        core = EngineCore(
            store: GameStore(file: storage), finder: finder, model: model, cryptography: .fast,
            patience: .milliseconds(500)
        ) { [weak self] in self?.updates.append($0) }
        send(.configure(settings))
    }

    func send(_ command: EngineCommand) { core.handle(command) }

    var snapshots: [Snapshot] { updates.compactMap(\.snapshot) }
    var snapshot: Snapshot? { updates.last?.snapshot }
    var table: TableState? { snapshot?.table }
    var seatNames: [String?] { snapshot?.lobby?.seats.map { $0?.name } ?? [] }
    var session: Session { core.session! }

    /// Starts a game against bots.
    func startLocal(walls: [Int: [TileID]] = [:]) async throws {
        send(.local)
        session.riggedWalls = walls
        send(.start)
        try await until("the first tiles") { table?.prompt != nil || table?.result != nil }
    }

    /// Answers the question on the table, if there is one, by discarding the drawn tile or passing.
    func play() {
        guard let prompt = table?.prompt else { return }
        if prompt.kind == .call { return send(.act(prompt: prompt.id, .pass)) }
        let drawn = table?.seats[0].drawn?.i
        let index = prompt.discards.first { $0 == drawn } ?? prompt.discards.last!
        send(.act(prompt: prompt.id, .discard(index: index, riichi: false)))
    }

    func play(until what: String, at location: SourceLocation = #_sourceLocation, _ condition: @EngineActor () -> Bool) async throws {
        try await until(what, at: location) {
            if condition() { return true }
            play()
            return false
        }
    }
}

struct NoRooms: RoomFinder {
    struct Failure: LocalizedError {
        var errorDescription: String? { "no network" }
    }

    func meet(in room: String) async throws -> any Meeting { throw Failure() }
}

struct NoModel: LanguageModel {
    func choose(_ question: ModelQuestion) async throws -> Int { throw CancellationError() }
}
