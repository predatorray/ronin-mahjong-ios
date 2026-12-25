import Foundation

// What the engine tells the app to show. Mirrors core/src/snapshot.ts.
// Seats are listed in turn order from this device: 0 = me, 1 = right, 2 = across, 3 = left.
// Tiles are ids 0...135, nil when this device does not know them.

struct Snapshot: Codable, Equatable {
    enum Screen: String, Codable { case connecting, lobby, table }
    enum Mode: String, Codable { case local, online }

    var screen: Screen
    var mode: Mode
    var room: String?
    var isHost: Bool
    var connected: Int
    /// Online: false while this device has lost everybody else in the room.
    var linked: Bool
    var netError: String?
    var rules: RuleConfig
    var lobby: LobbyState?
    var table: TableState?
    var calls: [CallState]
}

struct RuleConfig: Codable, Equatable {
    enum Length: String, Codable { case east, hanchan }

    var length: Length = .hanchan
    var startingPoints = 25000
    var targetPoints = 30000
    var uma = [15, 5, -5, -15]
    var redFives = true
    var openTanyao = true
    var doubleRon = true
    var tripleRonAbort = true
    var doubleYakuman = true
    var kazoeYakuman = true
    var kiriageMangan = false
    var nagashiMangan = true
    var abortiveDraws = true
    var bust = true
    var agariYame = true
    /// Seconds for a turn (0 = unlimited) and for answering a call.
    var turnSeconds = 20
    var callSeconds = 8
    /// Size of the primes that shuffle the wall.
    var sraBits = 64
}

struct PlayerState: Codable, Equatable {
    /// `ai` is a language model that the host runs: Apple's (AgentModel), or any other when the host
    /// uses the web version.
    enum Kind: String, Codable { case human, bot, ai }

    var name: String
    var avatar: String
    var kind: Kind
    var botLevel: BotLevel?
    var isMe: Bool
}

enum BotLevel: String, Codable, CaseIterable, Identifiable {
    case easy, normal, hard
    var id: String { rawValue }
}

struct LobbyState: Codable, Equatable {
    /// By starting wind, east first.
    var seats: [PlayerState?]
    var canStart: Bool
}

struct CallState: Codable, Equatable, Identifiable {
    enum Line: String, Codable { case riichi, ron, tsumo, pon, chi, kan }

    var id: Int
    var seat: Int
    var line: Line
}

struct TableState: Codable, Equatable {
    /// Number of the hand, counted from the start of the game.
    var hand: Int
    var step: String
    /// 0...4 while the wall is being shuffled, otherwise nil.
    var shuffled: Int?
    var roundWind: Int
    var kyoku: Int
    var honba: Int
    var riichiSticks: Int
    var tilesLeft: Int?
    var doraIndicators: [Int]
    var doraKinds: [Int]
    var seats: [SeatState]
    var spectating: Bool
    var waits: [Wait]
    var furiten: Bool
    var prompt: Prompt?
    var result: HandResult?
    var final: [Standing]?
    var handsPlayed: Int
}

struct SeatState: Codable, Equatable {
    struct HeldTile: Codable, Equatable {
        /// Deck position: identifies the tile for as long as the hand lasts.
        var i: Int
        var t: Int?
    }

    struct Discard: Codable, Equatable {
        var i: Int
        var t: Int
        var riichi: Bool
        var called: Bool
        var drawn: Bool
    }

    /// The seat number in the room, as opposed to the position on this screen.
    var seat: Int
    var player: PlayerState
    /// 0 = east (dealer).
    var wind: Int
    var score: Int
    /// Whose turn it is; while a tile can be called, still the player it came from, whoever may call it.
    var active: Bool
    var riichi: Bool
    var disconnected: Bool
    var hand: [HeldTile]
    var drawn: HeldTile?
    var melds: [Meld]
    var discards: [Discard]
}

struct Meld: Codable, Equatable {
    enum Kind: String, Codable { case chi, pon, daiminkan, ankan, kakan }

    struct LaidTile: Codable, Equatable {
        var i: Int
        var t: Int
        var sideways: Bool
        var stacked: Bool
        var faceDown: Bool
    }

    var type: Kind
    /// Left to right as laid out on the table; a stacked tile lies on the one before it.
    var tiles: [LaidTile]
}

struct Wait: Codable, Equatable {
    var kind: Int
    /// Copies this player cannot see yet.
    var left: Int
}

struct Prompt: Codable, Equatable {
    enum Kind: String, Codable { case turn, call }
    enum Action: String, Codable { case ankan, kakan, pon, chi, kan }

    struct Option: Codable, Equatable {
        var action: Action
        var indices: [Int]
        var tiles: [Int]
    }

    var id: Int
    var kind: Kind
    /// Milliseconds since 1970, nil without a time limit.
    var deadline: Double?
    var total: Double
    var discards: [Int]
    var riichi: [Int]
    /// What the hand would wait for after discarding a tile, by deck position.
    var waitsAfter: [String: [Wait]]
    var tsumo: Bool
    var ron: Bool
    var kyuushu: Bool
    var options: [Option]
    /// The tile that can be called.
    var tile: Int?
}

struct HandResult: Codable, Equatable {
    struct Yaku: Codable, Equatable {
        var id: String
        var name: String
        var han: Int
        var yakuman: Int
    }

    struct Win: Codable, Equatable {
        var seat: Int
        /// nil = self-draw.
        var from: Int?
        var hand: [Int]
        var winTile: Int
        var melds: [Meld]
        var han: Int
        var fu: Int
        var yakuman: Int
        var limit: String
        var points: Int
        var pao: Int?
        var yaku: [Yaku]
        var dora: Int
        var aka: Int
        var ura: Int
    }

    struct Tenpai: Codable, Equatable {
        var seat: Int
        var hand: [Int]
        var melds: [Meld]
    }

    enum Kind: String, Codable { case win, draw }

    var roundWind: Int
    var kyoku: Int
    var honba: Int
    var type: Kind
    var draw: String?
    var note: String?
    var wins: [Win]
    var tenpai: [Tenpai]
    var nagashi: [Int]
    var deltas: [Int]
    var scoresAfter: [Int]
    var doraIndicators: [Int]
    var uraIndicators: [Int]
    /// This device still has to confirm.
    var waitingForMe: Bool
}

struct Standing: Codable, Equatable {
    var seat: Int
    var rank: Int
    var score: Int
    var points: Double
}

/// A game that can be continued.
struct SavedGame: Codable, Equatable {
    var mode: Snapshot.Mode
    var room: String?
    var isHost: Bool?
}
