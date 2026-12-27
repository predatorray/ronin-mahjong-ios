import Foundation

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

    /// A name can come from another device, and has to fit on the table.
    static func limited(_ name: String) -> String { String(name.prefix(24)) }
}

/// What changes a game. All devices get the same events in the same order.
enum GameEvent: Codable, Sendable {
    /// From the host.
    case start([Player], RuleConfig)
    /// From the host: somebody else plays the seat from now on. The hand is dealt again, because the
    /// keys of the seat are gone.
    case replace(seat: Int, Player)
    /// From whoever plays the seat. Events of an earlier hand can come late, and are ignored.
    case hand(Int, seat: Int, HandEvent)
}

enum HandEvent: Codable, Sendable {
    // dealing
    case shuffled([Card])
    case locked([Card], fingerprints: [Data])
    /// Keys to tiles that others hold, or that everybody may see.
    case keys([KeyShare])
    // From here on, players show tiles that they hold, by publishing their own key.
    // the player's own turn
    case discard(KeyShare, riichi: Bool)
    case tsumo([KeyShare])
    case kyuushu([KeyShare])
    case ankan([KeyShare])
    case kakan(KeyShare)
    // somebody else's tile
    case answer(CallAnswer, hand: [KeyShare]?)
    /// The tiles for a call that nobody had precedence over.
    case meld([KeyShare])
    case cancelMeld
    // the end of a hand
    /// The hand if it is ready, otherwise nil.
    case tenpai([KeyShare]?)
    /// Cards that turned out not to be a tile, or one that is somewhere else too.
    case spoiled([KeyShare])
    /// The seed of all keys, see ``SeatKeys``.
    case audit(seed: Data)
    case ready
}

/// How a player answers a tile that can be called.
enum CallAnswer: String, Codable, Sendable { case pass, ron, pon, chi, kan }
