import Foundation

/// What the app asks of the engine. Mirrors `Command` in core/src/bridge.ts.
enum EngineCommand: Equatable {
    case configure(EngineSettings)
    case local
    case host
    case join(room: String)
    /// Continue the saved game.
    case resume
    case discardSaved
    /// Leave for good.
    case leave
    /// Close the game but keep it, to be continued with `resume`.
    case pause
    case reconnect
    /// About to be suspended by the system.
    case suspend
    case foreground(awayMs: Int)
    case setRules(RuleConfig)
    case setBotLevel(BotLevel)
    case fillBots(BotLevel)
    case setBot(index: Int, avatar: String?, level: BotLevel)
    /// Seat an AI agent. This device has to answer its questions.
    case setAgent(index: Int, avatar: String?)
    case openSeat(index: Int)
    case start
    case act(prompt: Int, TableAction)
    /// Seen the result of the hand.
    case ready
    case replaceWithBot(seat: Int)
    /// What the language model chose for an `ask` message, nil when it failed.
    case answer(id: Int, choice: Int?)
}

enum TableAction: Equatable {
    case discard(index: Int, riichi: Bool)
    case tsumo, ron, pass, kyuushu
    case option(Prompt.Option)
}

struct EngineSettings: Codable, Equatable {
    var name: String
    var avatar: String
    /// Character names in the language of the app, for the bots.
    var botNames: [String: String]
    var rules: RuleConfig
    var botDelayMs: Int
    var autoRiichiDiscard: Bool
    var network: NetworkSettings
}

/// How players find each other. Empty values mean the default: the PeerJS cloud and no TURN server.
/// The signalling server has to speak TLS: the engine's page is secure and may not open other sockets.
struct NetworkSettings: Codable, Equatable {
    var peerHost: String?
    var peerPort: Int?
    var peerPath: String?
    var turnUrl: String?
    var turnUsername: String?
    var turnCredential: String?
}

/// A question of the engine to the language model. Mirrors `Question` in core/src/builtinModel.ts.
struct ModelQuestion: Codable, Equatable {
    var id: Int
    var instructions: String
    var prompt: String
    /// The choices are numbered from 1 to this.
    var choices: Int
}

/// What the engine tells the app. Mirrors `Message` in core/src/bridge.ts.
enum EngineMessage: Decodable, Equatable {
    case hello(saved: SavedGame?)
    case snapshot(Snapshot?, saved: SavedGame?)
    case error(String)
    /// An AI agent has to decide.
    case ask(ModelQuestion)
    /// The answer to this question is not needed any more.
    case forget(id: Int)

    private enum Keys: String, CodingKey { case type, saved, snapshot, message, id }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        let saved = try c.decodeIfPresent(SavedGame.self, forKey: .saved)
        switch try c.decode(String.self, forKey: .type) {
        case "hello": self = .hello(saved: saved)
        case "snapshot": self = .snapshot(try c.decodeIfPresent(Snapshot.self, forKey: .snapshot), saved: saved)
        case "ask": self = .ask(try ModelQuestion(from: decoder))
        case "forget": self = .forget(id: try c.decode(Int.self, forKey: .id))
        case let type:
            self = .error(try c.decodeIfPresent(String.self, forKey: .message) ?? type)
        }
    }
}

extension EngineCommand: Encodable {
    private enum Keys: String, CodingKey {
        case cmd, settings, room, awayMs, rules, level, index, avatar, prompt, action, seat, id, choice
    }

    private struct ActionBody: Encodable {
        var type: String
        var index: Int?
        var riichi: Bool?
        var indices: [Int]?
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        func name(_ cmd: String) throws { try c.encode(cmd, forKey: .cmd) }
        switch self {
        case .configure(let settings):
            try name("configure")
            try c.encode(settings, forKey: .settings)
        case .local: try name("local")
        case .host: try name("host")
        case .join(let room):
            try name("join")
            try c.encode(room, forKey: .room)
        case .resume: try name("resume")
        case .discardSaved: try name("discardSaved")
        case .leave: try name("leave")
        case .pause: try name("pause")
        case .reconnect: try name("reconnect")
        case .suspend: try name("suspend")
        case .foreground(let awayMs):
            try name("foreground")
            try c.encode(awayMs, forKey: .awayMs)
        case .setRules(let rules):
            try name("setRules")
            try c.encode(rules, forKey: .rules)
        case .setBotLevel(let level):
            try name("setBotLevel")
            try c.encode(level, forKey: .level)
        case .fillBots(let level):
            try name("fillBots")
            try c.encode(level, forKey: .level)
        case .setBot(let index, let avatar, let level):
            try name("setBot")
            try c.encode(index, forKey: .index)
            try c.encodeIfPresent(avatar, forKey: .avatar)
            try c.encode(level, forKey: .level)
        case .setAgent(let index, let avatar):
            try name("setAgent")
            try c.encode(index, forKey: .index)
            try c.encodeIfPresent(avatar, forKey: .avatar)
        case .openSeat(let index):
            try name("openSeat")
            try c.encode(index, forKey: .index)
        case .start: try name("start")
        case .act(let prompt, let action):
            try name("act")
            try c.encode(prompt, forKey: .prompt)
            let body: ActionBody
            switch action {
            case .discard(let index, let riichi): body = ActionBody(type: "discard", index: index, riichi: riichi)
            case .tsumo: body = ActionBody(type: "tsumo")
            case .ron: body = ActionBody(type: "ron")
            case .pass: body = ActionBody(type: "pass")
            case .kyuushu: body = ActionBody(type: "kyuushu")
            case .option(let option): body = ActionBody(type: option.action.rawValue, indices: option.indices)
            }
            try c.encode(body, forKey: .action)
        case .ready: try name("ready")
        case .replaceWithBot(let seat):
            try name("replaceWithBot")
            try c.encode(seat, forKey: .seat)
        case .answer(let id, let choice):
            try name("answer")
            try c.encode(id, forKey: .id)
            try c.encode(choice, forKey: .choice)
        }
    }
}
