/// Who sits where before the game starts, and by which rules they will play. Belongs to the host.
struct Lobby: Codable, Equatable, Sendable {
    /// By starting wind, east first.
    var seats: [Player?] = [nil, nil, nil, nil]
    var rules = RuleConfig()

    /// The characters in the order bots get them. The app knows how to draw and name them.
    static let avatars = ["sakura", "yuki", "rin", "akane", "mei", "hana", "kaede", "aoi"]

    var freeSeat: Int? { seats.firstIndex { $0 == nil } }

    /// A character that nobody plays yet.
    var unusedAvatar: String {
        Lobby.avatars.first { avatar in !seats.contains { $0?.avatar == avatar } } ?? Lobby.avatars[0]
    }

    func seat(of peer: String) -> Int? {
        seats.firstIndex { $0?.kind == .human && $0?.controller == peer }
    }
}

/// What a game starts with.
struct GameStart: Codable, Equatable, Sendable {
    /// Counts up if the host changes something before the game has begun. Goes with all messages of the
    /// game, so only devices with the same number can play together.
    var number: UInt8 = 1
    /// The peer that may replace players.
    var host: String
    /// Whoever sits in the four seats.
    var players: [Player]
    var rules: RuleConfig

    /// The devices that play.
    var members: Set<String> { Set(players.map(\.controller)) }

    /// nil if it makes no sense. It can come from another device.
    var state: GameState? {
        var state = GameState(host: host)
        try? state.apply(.start(players, rules), from: host)
        return state.phase == .playing ? state : nil
    }
}
