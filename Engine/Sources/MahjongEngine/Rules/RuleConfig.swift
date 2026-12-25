/// The rules of a game. The defaults are those of most online rooms (Tenhou, Mahjong Soul).
public struct RuleConfig: Codable, Equatable, Sendable {
    public enum Length: String, Codable, Sendable { case east, hanchan }

    public var length = Length.hanchan
    public var startingPoints = 25000
    /// Points that somebody needs for the game to end after its last hand. Otherwise it goes on into
    /// the west round.
    public var targetPoints = 30000
    /// For the 1st to the 4th place, in thousands.
    public var uma = [15, 5, -5, -15]
    public var redFives = true
    public var openTanyao = true
    public var doubleRon = true
    /// Three wins on one discard abort the hand.
    public var tripleRonAbort = true
    /// The rarest forms of some yakuman count double.
    public var doubleYakuman = true
    /// 13 han without a yakuman count as one.
    public var kazoeYakuman = true
    /// 4 han 30 fu and 3 han 60 fu are rounded up to a mangan.
    public var kiriageMangan = false
    public var nagashiMangan = true
    public var abortiveDraws = true
    /// The game ends when somebody has less than zero points.
    public var bust = true
    /// A dealer in first place ends the game in the last hand.
    public var agariYame = true
    /// Seconds for a turn (0 = unlimited) and for answering a call.
    public var turnSeconds = 20
    public var callSeconds = 8

    public init() {}

    /// Whether the rules make sense. They can come from another device.
    var isValid: Bool {
        uma.count == 4 && (1000...1_000_000).contains(startingPoints) && (0...1_000_000).contains(targetPoints)
            && uma.allSatisfy { (-1000...1000).contains($0) }
            && (0...3600).contains(turnSeconds) && (0...3600).contains(callSeconds)
    }
}
