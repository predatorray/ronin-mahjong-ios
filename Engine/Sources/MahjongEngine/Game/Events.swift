import Foundation
import MentalPokerToolkit

public enum PlayerKind: String, Codable, Sendable {
    case human, bot
    /// A language model on the host's device.
    case ai
}

public enum BotLevel: String, Codable, CaseIterable, Identifiable, Sendable {
    case easy, normal, hard
    public var id: String { rawValue }
}

struct Player: Codable, Equatable, Sendable {
    /// The peer whose device plays for the seat. For bots and agents it is the host.
    var controller: String
    var name: String
    var avatar: String
    var kind: PlayerKind
    var botLevel: BotLevel?
}

/// What changes a game. All devices get the same events in the same order.
enum GameEvent: Codable, Sendable {
    /// From the host.
    case start([Player], RuleConfig, primeBits: Int)
    /// From the host: somebody else plays the seat from now on. The hand is dealt again, because the
    /// keys of the seat are gone.
    case replace(seat: Int, Player)
    /// From whoever plays the seat. Events of an earlier hand can come late, and are ignored.
    case hand(Int, seat: Int, HandEvent)
}

enum HandEvent: Codable, Sendable {
    // dealing
    case primes(PublicKey)
    case shuffled([Packed])
    case locked([Packed], fingerprints: [Data])
    /// Keys to tiles that everybody may see.
    case reveal([KeyShare])
    // the player's own turn
    case discard(RevealedTile, riichi: Bool)
    case tsumo([RevealedTile])
    case kyuushu([RevealedTile])
    case ankan([RevealedTile])
    case kakan(RevealedTile)
    // somebody else's tile
    case answer(CallAnswer, hand: [RevealedTile]?)
    /// The tiles for a call that nobody had precedence over.
    case meld([RevealedTile])
    case cancelMeld
    // the end of a hand
    /// The hand if it is ready, otherwise nil.
    case tenpai([RevealedTile]?)
    case audit([TileKey])
    case ready
}

/// How a player answers a tile that can be called.
enum CallAnswer: String, Codable, Sendable { case pass, ron, pon, chi, kan }
