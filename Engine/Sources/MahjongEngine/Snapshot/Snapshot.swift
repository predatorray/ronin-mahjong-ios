import Foundation

// What the app shows.
// Seats are listed in turn order from this device: 0 = me, 1 = right, 2 = across, 3 = left.
// Tiles are nil when this device does not know them.

public struct Snapshot: Equatable, Sendable {
    public enum Screen: Sendable { case connecting, lobby, table }

    public var screen: Screen
    public var mode: GameMode
    /// The code of the room, online.
    public var room: String?
    public var isHost: Bool
    /// How many devices are connected, including this one.
    public var connected: Int
    /// Online: false while this device has lost everybody it needs.
    public var linked: Bool
    public var problem: RoomProblem?
    public var rules: RuleConfig
    public var lobby: LobbyState?
    public var table: TableState?
    public var calls: [CallState]
}

public enum GameMode: String, Codable, Sendable { case local, online }

/// Why this device is not in the room.
public enum RoomProblem: Equatable, Sendable {
    /// The host of this room is not nearby. The search goes on.
    case notFound
    /// All seats are taken. The player gets one as soon as it is free.
    case full
    /// The game has started without this player.
    case alreadyStarted
    /// The host has given the player's seat to somebody else, or to a bot.
    case removed
    /// The host has another version of the app.
    case otherVersion
    /// The host has not told everybody the same, or a device has got other events than the others.
    /// Somebody's app is not the real one.
    case tampered
    /// The player has not allowed the app to use the local network.
    case accessDenied
    /// Something else that the system tells.
    case unavailable(String)
}

public struct PlayerState: Equatable, Sendable {
    public var name: String
    public var avatar: String
    public var kind: PlayerKind
    public var botLevel: BotLevel?
    public var isMe: Bool
}

public struct LobbyState: Equatable, Sendable {
    /// By starting wind, east first.
    public var seats: [PlayerState?]
    public var canStart: Bool
}

/// A call that a player just made, for the speech bubbles, voices and cut-ins.
public struct CallState: Equatable, Identifiable, Sendable {
    public enum Line: String, Sendable { case riichi, ron, tsumo, pon, chi, kan }

    public var id: Int
    public var seat: Int
    public var line: Line
}

public struct TableState: Equatable, Sendable {
    /// Number of the hand, counted from the start of the game.
    public var hand: Int
    public var step: HandStep
    /// How many have had their turn while the wall is being shuffled, and then locked; otherwise nil.
    public var shuffled: Int?
    /// 0 = east.
    public var roundWind: Int
    public var kyoku: Int
    public var honba: Int
    public var riichiSticks: Int
    public var tilesLeft: Int?
    public var doraIndicators: [TileID]
    public var doraKinds: [TileKind]
    public var seats: [SeatState]
    /// This device has no seat.
    public var spectating: Bool
    public var waits: [Wait]
    public var furiten: Bool
    public var prompt: Prompt?
    public var result: HandResult?
    public var final: [Standing]?
    public var handsPlayed: Int
}

public struct SeatState: Equatable, Sendable {
    public struct HeldTile: Equatable, Sendable {
        /// The place in the deck. It identifies the tile for as long as the hand lasts.
        public var i: Int
        public var t: TileID?
    }

    public struct Discard: Equatable, Sendable {
        public var i: Int
        public var t: TileID
        public var riichi: Bool
        public var called: Bool
        /// Discarded right after it was drawn.
        public var drawn: Bool
    }

    /// The seat number in the room, as opposed to the position on this screen.
    public var seat: Int
    public var player: PlayerState
    /// 0 = east (dealer).
    public var wind: Int
    public var score: Int
    /// Whose turn it is; while a tile can be called, still the player it came from, whoever may call it.
    public var active: Bool
    public var riichi: Bool
    public var disconnected: Bool
    /// Sorted when known, without the drawn tile.
    public var hand: [HeldTile]
    public var drawn: HeldTile?
    public var melds: [Meld]
    public var discards: [Discard]
}

public struct Meld: Equatable, Sendable {
    public struct LaidTile: Equatable, Sendable {
        public var i: Int
        public var t: TileID
        public var sideways = false
        public var stacked = false
        public var faceDown = false
    }

    public var type: MeldKind
    /// Left to right as laid out on the table; a stacked tile lies on the one before it.
    public var tiles: [LaidTile]
}

public struct Wait: Equatable, Sendable {
    public var kind: TileKind
    /// Copies this player cannot see yet.
    public var left: Int
}

public struct Prompt: Equatable, Sendable {
    public enum Kind: Sendable { case turn, call }
    public enum Action: Sendable { case ankan, kakan, pon, chi, kan }

    public struct Option: Equatable, Sendable {
        public var action: Action
        public var indices: [Int]
        public var tiles: [TileID]
    }

    public var id: Int
    public var kind: Kind
    /// nil without a time limit.
    public var deadline: Date?
    /// The full time for the decision in seconds.
    public var total: Double
    public var discards: [Int] = []
    public var riichi: [Int] = []
    /// What the hand would wait for after discarding a tile.
    public var waitsAfter: [Int: [Wait]] = [:]
    public var tsumo = false
    public var ron = false
    public var kyuushu = false
    public var options: [Option] = []
    /// The tile that can be called.
    public var tile: TileID?
}

public struct HandResult: Equatable, Sendable {
    public struct ScoredYaku: Equatable, Sendable {
        public var yaku: Yaku
        public var han: Int
        public var yakuman: Int
    }

    public struct Win: Equatable, Sendable {
        public var seat: Int
        /// nil = self-draw.
        public var from: Int?
        public var hand: [TileID]
        public var winTile: TileID
        public var melds: [Meld]
        public var han: Int
        public var fu: Int
        public var yakuman: Int
        public var limit: ScoreLimit?
        public var points: Int
        /// Who had to pay for the others.
        public var pao: Int?
        public var yaku: [ScoredYaku]
        public var dora: Int
        public var aka: Int
        public var ura: Int
    }

    public struct Tenpai: Equatable, Sendable {
        public var seat: Int
        public var hand: [TileID]
        public var melds: [Meld]
    }

    public var roundWind: Int
    public var kyoku: Int
    public var honba: Int
    /// nil if somebody has won.
    public var draw: DrawReason?
    public var wins: [Win]
    public var tenpai: [Tenpai]
    public var nagashi: [Int]
    /// Who has changed the deck, and pays a penalty for it.
    public var culprit: Int?
    public var deltas: [Int]
    public var scoresAfter: [Int]
    public var doraIndicators: [TileID]
    public var uraIndicators: [TileID]
    /// This device still has to confirm.
    public var waitingForMe: Bool
}

public struct Standing: Equatable, Sendable {
    public var seat: Int
    public var rank: Int
    public var score: Int
    public var points: Double
}

/// A game that can be continued.
public struct SavedGame: Equatable, Sendable {
    public var mode: GameMode
    public var room: String?
}
