import Foundation

/// Everything about a game that all players know. It only changes by events (Reducer.swift), so it is
/// the same on every device.
struct GameState: Codable, Sendable {
    enum Phase: String, Codable { case waiting, playing, ended }

    /// The peer that may start the game and replace players.
    let host: String
    var phase = Phase.waiting
    var players: [Player] = []
    var rules = RuleConfig()
    var scores = [0, 0, 0, 0]
    /// 0 = east, 1 = south, 2 = west.
    var roundWind = 0
    /// 1...4, the number of the hand in the round.
    var kyoku = 1
    /// Counters for hands that the dealer has won, or nobody.
    var honba = 0
    var riichiSticks = 0
    var handsPlayed = 0
    var hand: HandState?
    var final: [FinalStanding]?

    init(host: String) {
        self.host = host
    }

    static let seats = 0..<4

    func seats(playedBy peer: String) -> [Int] {
        players.indices.filter { players[$0].controller == peer }
    }
}

struct FinalStanding: Codable, Equatable, Sendable {
    var seat: Int
    /// 1...4
    var rank: Int
    var score: Int
    /// The result in thousands, with uma and oka.
    var points: Double
}

/// The places of the tiles in the shuffled deck.
enum Wall {
    /// 13 tiles for each player come first, those of the dealer before the others.
    static let firstDraw = 52
    /// The last 14 tiles are the dead wall. Every kan takes one tile more out of the live wall.
    static let deadWall = 122
    static let kanDraws = 122
    static let doraIndicators = 126
    static let uraIndicators = 131
}

public enum HandStep: String, Codable, Sendable {
    // dealing
    case shuffle, lock
    /// A player has to discard, declare a kan or win.
    case turn
    /// The others can call the tile.
    case calls
    /// The player who called shows the tiles for it.
    case meld
    /// The wall is used up: who is ready?
    case tenpai
    /// Everybody publishes their keys, to prove that nobody has changed the deck.
    case audit
    case result
}

/// One hand (kyoku) of the game.
struct HandState: Codable, Sendable {
    /// Counted from the start of the game.
    let number: Int
    let dealer: Int
    var step = HandStep.shuffle { didSet { moment += 1 } }
    /// Counts the steps, to tell one turn or call from the next.
    private(set) var moment = 0

    // the deck, see TileCipher.swift
    /// The encrypted deck as each player has left it: first shuffled by the four, then locked.
    var decks: [[Card]] = []
    /// Of the keys, by seat and position.
    var fingerprints: [[Data]] = [[], [], [], []]
    /// The keys that were published so far, by position and seat.
    var keys = [[TileKey?]](repeating: [nil, nil, nil, nil], count: Tile.count)
    /// The tiles that everybody knows, by position.
    var faces = [TileID?](repeating: nil, count: Tile.count)
    /// The places of tiles that everybody will know as soon as all keys are there.
    var revealing: Set<Int> = []

    // the table
    var seats = [Seat](repeating: Seat(), count: 4)
    var nextDraw = Wall.firstDraw
    /// The indicators that are turned over.
    var doraCount = 0
    /// Indicators to turn over after the next discard.
    var doraPending = 0
    var turn: Int
    /// The position of the tile that was drawn in this turn; nil after a call.
    var drawn: Int?
    var drewAfterKan = false
    /// What may not be discarded right after a call (kuikae).
    var forbidden: [TileKind] = []
    var window: CallWindow?
    var pendingMeld: PendingMeld?

    // the end
    var ending: Ending?
    /// Who has changed the deck, or has not proved the contrary.
    var culprit: Int?
    var outcome: HandOutcome?

    init(number: Int, dealer: Int) {
        self.number = number
        self.dealer = dealer
        turn = dealer
    }

    var isDealt: Bool { step != .shuffle && step != .lock }
    /// The tiles are on the table, and nothing is decided.
    var isPlaying: Bool { isDealt && step != .audit && step != .result }
    /// The encrypted deck.
    var deck: [Card] { decks.last ?? Card.tiles }
    /// Whose turn it is to shuffle, or to lock.
    var dealingSeat: Int { decks.count % 4 }
    var kanCount: Int { seats.reduce(0) { $0 + $1.kanCount } }
    /// The tiles that can still be drawn.
    var tilesLeft: Int { Wall.deadWall - kanCount - nextDraw }
    /// Whether anybody has called or declared a kan. That ends the special rules for the first turn.
    var isInterrupted: Bool { seats.contains { !$0.melds.isEmpty } }

    func wind(of seat: Int) -> TileKind { Kind.east + (seat - dealer + 4) % 4 }

    func faces(at positions: some Sequence<Int>) -> [TileID] { positions.compactMap { faces[$0] } }

    var doraIndicators: [TileID] { faces(at: (0..<doraCount).map { Wall.doraIndicators + $0 }) }
    var uraIndicators: [TileID] { faces(at: (0..<doraCount).map { Wall.uraIndicators + $0 }) }
    var dora: [TileKind] { doraIndicators.map { Kind.dora(indicatedBy: Tile.kind($0)) } }
}

extension HandState {
    /// What a player has on the table in one hand.
    struct Seat: Codable, Sendable {
        struct Discard: Codable, Equatable, Sendable {
            var position: Int
            var tile: TileID
            /// Discarded right after it was drawn.
            var wasDrawn: Bool
            var isRiichi: Bool
            var calledBy: Int?
        }

        struct Riichi: Codable, Equatable, Sendable {
            /// Which of the player's discards it was.
            var discard: Int
            /// Declared in the first turn.
            var isDouble: Bool
            var ippatsu = true
            /// Paid for, once nobody won on the discard.
            var isAccepted = false
        }

        /// The positions of the tiles in the hand.
        var tiles: [Int] = []
        var melds: [DeclaredMeld] = []
        var discards: [Discard] = []
        var riichi: Riichi?
        /// The kinds that the player did not win on since the last own discard, and since riichi.
        var passed: Set<TileKind> = []
        var passedInRiichi: Set<TileKind> = []
        /// Who pays for the yakuman that their tile completed.
        var liable: Int?
        var isTenpai: Bool?
        /// After the hand.
        var keys: SeatKeys?
        var isReady = false

        var kanCount: Int { melds.count(where: \.isKan) }
        var hasRiichi: Bool { riichi?.isAccepted ?? false }
    }
}

/// The moment after a discard or a kan in which the others can take the tile.
struct CallWindow: Codable, Sendable {
    enum Source: String, Codable { case discard, kakan, ankan }

    var source: Source
    var from: Int
    var position: Int
    var tile: TileID
    /// The last tile of the wall was drawn: only a win is possible.
    var isLast = false
    /// By seat, nil while the player thinks.
    var answers: [CallAnswer?]
    /// The tiles of the kan that waits for this.
    var kan: [Int] = []

    init(_ source: Source, from: Int, position: Int, tile: TileID, isLast: Bool = false, kan: [Int] = []) {
        self.source = source
        self.from = from
        self.position = position
        self.tile = tile
        self.isLast = isLast
        self.kan = kan
        answers = [nil, nil, nil, nil]
        answers[from] = .pass
    }
}

struct PendingMeld: Codable, Sendable {
    var seat: Int
    var kind: MeldKind
    var window: CallWindow
}

public enum DrawReason: String, Codable, Sendable {
    /// The wall is used up.
    case exhaustive
    /// Nine terminals and honors, four winds, four riichi, four kans, three rons.
    case kyuushu, suufon, suucha, suukaikan, sanchahou
    /// A bot took over from somebody.
    case replaced
    /// Somebody has changed the deck.
    case tampered
}

enum Ending: Codable, Sendable {
    case wins([WinRecord])
    case draw(DrawReason)
}

struct WinRecord: Codable, Sendable {
    var seat: Int
    /// Whose tile it was, nil for a tsumo.
    var from: Int?
    /// The hand, including the winning tile.
    var tiles: [Int]
    var winningTile: TileID
    var flags: WinFlags
}

/// The result of a hand.
struct HandOutcome: Codable, Sendable {
    struct Win: Codable, Sendable {
        var seat: Int
        var from: Int?
        var score: Score
        var hand: [TileID]
        var winningTile: TileID
        var points: Int
        var liable: Int?
    }

    var roundWind: Int
    var kyoku: Int
    var honba: Int
    var wins: [Win] = []
    var draw: DrawReason?
    /// The seats that were ready in an exhaustive draw.
    var tenpai: [Int] = []
    var nagashi: [Int] = []
    /// Who has cheated, and pays a penalty.
    var culprit: Int?
    /// The change of the scores, without riichi sticks that were paid in the hand.
    var deltas = [0, 0, 0, 0]
    var scores = [0, 0, 0, 0]
    var uraIndicators: [TileID] = []
}
