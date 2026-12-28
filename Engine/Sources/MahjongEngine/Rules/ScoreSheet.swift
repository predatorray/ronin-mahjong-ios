/// A hand from a game at a real table. The player puts in the tiles and how the hand was won, and the
/// sheet tells what it is worth. It takes only tiles that can be there: no fifth copy, no 15th tile.
public struct ScoreSheet: Equatable, Sendable {
    /// Where the next tile goes.
    public enum Place: CaseIterable, Sendable { case hand, chi, pon, kan, ankan, dora, ura }

    public enum Riichi: Sendable { case none, single, double }

    public enum Circumstance: Sendable {
        case ippatsu
        /// The last tile of the wall, or the discard after it.
        case lastTile
        /// The tile drawn after a kan, or the one that somebody made a kan with.
        case kanTile
        /// Before the first discard.
        case firstTurn
    }

    public enum Verdict: Equatable, Sendable {
        /// This many tiles are missing.
        case incomplete(Int)
        case notWinning
        case noYaku
        case win(Value)
    }

    /// What a hand is worth, and who pays it. The points include the honba, but no riichi sticks.
    public struct Value: Equatable, Sendable {
        public var win: HandResult.Win
        /// For a tsumo. The same if the winner is the dealer.
        public var fromDealer: Int
        public var fromOthers: Int
    }

    /// The tiles in the hand, in the order in which they were put in.
    private var concealed: [TileID] = []
    private var declared: [DeclaredMeld] = []
    /// The last tile that was put in, unless the player chose another one.
    public private(set) var winningTile: TileID?
    public private(set) var doraIndicators: [TileID] = []
    public private(set) var uraIndicators: [TileID] = []
    /// What the player chose. It only counts as far as it is possible with the rest.
    private var wantedRiichi = Riichi.none
    private var wanted: Set<Circumstance> = []

    public var isTsumo = false
    /// 0 = east.
    public var seatWind = 0
    public var roundWind = 0
    public var honba = 0
    public var rules: RuleConfig

    public init(rules: RuleConfig = RuleConfig()) {
        self.rules = rules
    }

    // MARK: Tiles

    /// The tiles in the hand but the winning one, sorted.
    public var hand: [TileID] { concealed.filter { $0 != winningTile }.sorted() }
    public var melds: [Meld] { declared.map { Meld($0, of: 0) } }

    /// How many tiles are still missing in the hand.
    private var missing: Int { 14 - 3 * declared.count - concealed.count }

    /// - Parameter isRed: the red five of this suit.
    public func canPut(_ kind: TileKind, isRed: Bool = false, in place: Place) -> Bool {
        tiles(for: kind, isRed: isRed, in: place) != nil
    }

    /// Adds a tile, or a whole meld: the run that starts with this tile, or three or four of it.
    public mutating func put(_ kind: TileKind, isRed: Bool = false, in place: Place) {
        guard var tiles = tiles(for: kind, isRed: isRed, in: place) else { return }
        switch place {
        case .hand:
            concealed += tiles
            winningTile = tiles[0]
        case .dora: doraIndicators += tiles
        case .ura: uraIndicators += tiles
        case .ankan:
            // the outer tiles lie face down
            tiles.sort { !Tile.isRed($0) && Tile.isRed($1) }
            tiles.swapAt(2, 3)
            declared.append(DeclaredMeld(kind: .ankan, positions: tiles, tiles: tiles))
        case .chi, .pon, .kan:
            let kind: MeldKind = place == .chi ? .chi : place == .pon ? .pon : .daiminkan
            declared.append(DeclaredMeld(kind: kind, positions: tiles, tiles: tiles, calledTile: tiles[0], from: 3))
        }
    }

    public func canTakeBack(from place: Place) -> Bool {
        switch place {
        case .hand: !concealed.isEmpty
        case .chi, .pon, .kan, .ankan: !declared.isEmpty
        case .dora: !doraIndicators.isEmpty
        case .ura: !uraIndicators.isEmpty
        }
    }

    /// Removes the winning tile, which is the last one or the one that the player chose, or the last meld
    /// or indicator.
    public mutating func takeBack(from place: Place) {
        guard canTakeBack(from: place) else { return }
        switch place {
        case .hand:
            concealed.removeAll { $0 == winningTile }
            winningTile = concealed.last
        case .chi, .pon, .kan, .ankan: declared.removeLast()
        case .dora: doraIndicators.removeLast()
        case .ura: uraIndicators.removeLast()
        }
    }

    public mutating func win(on tile: TileID) {
        if concealed.contains(tile) { winningTile = tile }
    }

    public mutating func removeMeld(at index: Int) {
        declared.remove(at: index)
    }

    /// Whether a meld has the red five. nil if there is no choice.
    public func hasRedFive(meld index: Int) -> Bool? {
        guard rules.redFives, let five = declared[index].tiles.first(where: { Kind.isFive(Tile.kind($0)) }) else { return nil }
        let hasRed = declared[index].tiles.contains(where: Tile.isRed)
        return copy(of: Tile.kind(five), isRed: !hasRed) == nil ? nil : hasRed
    }

    /// Exchanges a five of a meld for the red one, or back.
    public mutating func switchRedFive(meld index: Int) {
        guard let hasRed = hasRedFive(meld: index),
              let i = declared[index].tiles.firstIndex(where: { Kind.isFive(Tile.kind($0)) && Tile.isRed($0) == hasRed }),
              let other = copy(of: Tile.kind(declared[index].tiles[i]), isRed: !hasRed) else { return }
        var meld = declared[index]
        if meld.calledTile == meld.tiles[i] { meld.calledTile = other }
        meld.tiles[i] = other
        meld.positions = meld.tiles
        declared[index] = meld
    }

    /// Starts with the next hand. The winds, the honba and the rules stay.
    public mutating func clear() {
        var next = ScoreSheet(rules: rules)
        next.seatWind = seatWind
        next.roundWind = roundWind
        next.honba = honba
        self = next
    }

    public var isEmpty: Bool {
        concealed.isEmpty && declared.isEmpty && doraIndicators.isEmpty && uraIndicators.isEmpty
    }

    /// The tiles that go in together, or nil if they do not fit.
    private func tiles(for kind: TileKind, isRed: Bool, in place: Place) -> [TileID]? {
        switch place {
        case .hand:
            guard missing > 0 else { return nil }
            return copy(of: kind, isRed: isRed).map { [$0] }
        case .dora, .ura:
            // the first one and one for each kan
            guard (place == .dora ? doraIndicators : uraIndicators).count < 5 else { return nil }
            return copy(of: kind, isRed: isRed).map { [$0] }
        case .chi:
            guard missing >= 3, declared.count < 4, !Kind.isHonor(kind), kind % 9 <= 6 else { return nil }
            var run: [TileID] = []
            for next in kind...kind + 2 {
                // a run takes the red five if no other is left
                guard let tile = copy(of: next, isRed: isRed && next == kind) ?? copy(of: next, isRed: true) else { return nil }
                run.append(tile)
            }
            return run
        case .pon, .kan, .ankan:
            let free = copies(of: kind)
            let count = place == .pon ? 3 : 4
            guard missing >= 3, declared.count < 4, free.count >= count else { return nil }
            if isRed {
                guard let red = copy(of: kind, isRed: true) else { return nil }
                return [red] + free.filter { $0 != red }.prefix(count - 1)
            }
            return Array(free.prefix(count))
        }
    }

    /// The copies of a tile that are not on the sheet yet, the red five last.
    private func copies(of kind: TileKind) -> [TileID] {
        let used = Set(concealed + declared.flatMap(\.tiles) + doraIndicators + uraIndicators)
        return [1, 2, 3, 0].map { kind * 4 + $0 }.filter { !used.contains($0) }
    }

    private func copy(of kind: TileKind, isRed: Bool) -> TileID? {
        // without red fives the first copy is like the others
        copies(of: kind).first { rules.redFives ? Tile.isRed($0) == isRed : !isRed }
    }

    // MARK: How it was won

    /// Only possible with a closed hand.
    public var riichi: Riichi {
        get { canRiichi ? wantedRiichi : .none }
        set { wantedRiichi = newValue }
    }

    public var canRiichi: Bool { declared.areClosed }

    /// Whether this can have happened with these tiles.
    public func allows(_ circumstance: Circumstance) -> Bool {
        switch circumstance {
        case .ippatsu: riichi != .none
        case .lastTile: true
        case .kanTile:
            // the other three copies of a tile that somebody makes a kan with are theirs
            isTsumo ? declared.contains(where: \.isKan) : winningTile.map(isOnlyCopy) ?? false
        case .firstTurn: isTsumo && declared.isEmpty && riichi == .none
        }
    }

    private func isOnlyCopy(_ tile: TileID) -> Bool {
        copies(of: Tile.kind(tile)).count == 3
    }

    public subscript(circumstance: Circumstance) -> Bool {
        get {
            guard wanted.contains(circumstance), allows(circumstance) else { return false }
            // a kan ends the chance of an ippatsu
            return circumstance != .ippatsu || !isTsumo || !self[.kanTile]
        }
        set {
            guard newValue else {
                wanted.remove(circumstance)
                return
            }
            // these cannot happen together
            switch circumstance {
            case .ippatsu: if isTsumo { wanted.remove(.kanTile) }
            case .lastTile: wanted.subtract([.kanTile, .firstTurn])
            case .kanTile: wanted.remove(.lastTile)
            case .firstTurn: wanted.remove(.lastTile)
            }
            wanted.insert(circumstance)
        }
    }

    private var flags: WinFlags {
        WinFlags(
            riichi: riichi != .none,
            doubleRiichi: riichi == .double,
            ippatsu: self[.ippatsu],
            haitei: isTsumo && self[.lastTile],
            houtei: !isTsumo && self[.lastTile],
            rinshan: isTsumo && self[.kanTile],
            chankan: !isTsumo && self[.kanTile],
            tenhou: seatWind == 0 && self[.firstTurn],
            chiihou: seatWind != 0 && self[.firstTurn])
    }

    // MARK: What it is worth

    public var verdict: Verdict {
        guard missing == 0, let winningTile else { return .incomplete(missing) }
        guard Shanten.isComplete(Tile.counts(concealed), melds: declared.count) else { return .notWinning }
        func dora(_ indicators: [TileID]) -> [TileKind] { indicators.map { Kind.dora(indicatedBy: Tile.kind($0)) } }
        let score = WinningHand(
            concealed: concealed, melds: declared, winningTile: winningTile, isTsumo: isTsumo,
            seatWind: Kind.east + seatWind, roundWind: Kind.east + roundWind, flags: flags,
            dora: dora(doraIndicators), uraDora: dora(uraIndicators), rules: rules
        ).score()
        guard let score else { return .noYaku }
        let payment = Payment(basePoints: score.basePoints, winnerIsDealer: seatWind == 0, isTsumo: isTsumo, honba: honba)
        return .win(Value(
            win: HandResult.Win(
                seat: 0, from: isTsumo ? nil : 3, hand: hand, winTile: winningTile, melds: melds, score: score,
                points: payment.total),
            fromDealer: payment.fromDealer, fromOthers: payment.fromOthers))
    }
}
