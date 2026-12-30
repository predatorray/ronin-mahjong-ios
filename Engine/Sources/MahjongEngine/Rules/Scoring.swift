/// The patterns that give a hand its value. The app translates the names.
public enum Yaku: String, CaseIterable, Codable, Sendable {
    case riichi, doubleRiichi, ippatsu, menzenTsumo, haitei, houtei, rinshan, chankan
    case pinfu, tanyao, iipeikou, ryanpeikou, haku, hatsu, chun, seatWind, roundWind
    case chiitoitsu, chanta, junchan, honroutou, ittsu, sanshokuDoujun, sanshokuDoukou
    case toitoi, sanankou, sankantsu, shousangen, honitsu, chinitsu
    // yakuman
    case kokushi, kokushi13, suuankou, suuankouTanki, daisangen, shousuushii, daisuushii, tsuuiisou
    case chinroutou, ryuuiisou, chuuren, junseiChuuren, suukantsu, tenhou, chiihou
}

public enum ScoreLimit: String, Codable, Sendable {
    case mangan, haneman, baiman, sanbaiman
    case countedYakuman = "kazoe yakuman"
    case yakuman
    case doubleYakuman = "double yakuman"
    case tripleYakuman = "triple yakuman"
    case quadrupleYakuman = "quadruple yakuman"
    case quintupleYakuman = "quintuple yakuman"
    case sextupleYakuman = "sextuple yakuman"
}

/// What a win was like, apart from the tiles.
struct WinFlags: Codable, Equatable, Sendable {
    var riichi = false
    var doubleRiichi = false
    var ippatsu = false
    /// Won on the last tile: drawn, or discarded.
    var haitei = false
    var houtei = false
    /// Won on the tile drawn after a kan.
    var rinshan = false
    /// Took the tile of somebody's kan.
    var chankan = false
    /// Won before the first discard, as the dealer or as another player.
    var tenhou = false
    var chiihou = false
}

/// A hand that somebody wants to win with.
struct WinningHand {
    /// The tiles in the hand, including the winning one.
    var concealed: [TileID]
    var melds: [DeclaredMeld] = []
    var winningTile: TileID
    var isTsumo: Bool
    var seatWind: TileKind = Kind.east
    var roundWind: TileKind = Kind.east
    var flags = WinFlags()
    /// The kinds that the open indicators point to; one that appears twice counts twice.
    var dora: [TileKind] = []
    /// Only count after riichi.
    var uraDora: [TileKind] = []
    var rules = RuleConfig()
}

struct Score: Codable, Equatable, Sendable {
    struct Entry: Codable, Equatable, Sendable {
        var yaku: Yaku
        /// 0 for a yakuman.
        var han = 0
        /// How many yakuman it counts as, 0 for anything else.
        var yakuman = 0
    }

    var entries: [Entry]
    /// Including dora; 0 for a yakuman.
    var han: Int
    var fu: Int
    var dora = 0
    var redFives = 0
    var uraDora = 0
    var yakuman = 0
    var limit: ScoreLimit?
    /// What a player other than the dealer pays for a tsumo, before rounding.
    var basePoints: Int
}

extension WinningHand {
    /// The value of the hand, read in the way that gives the most. nil if it is not complete or has no
    /// yaku.
    func score() -> Score? {
        var best: Score?
        for reading in readings {
            guard let score = score(reading) else { continue }
            if let best, (score.basePoints, score.han, score.fu) <= (best.basePoints, best.han, best.fu) { continue }
            best = score
        }
        return best
    }

    /// Whether it is the hand with one of each terminal and honor. It can win on a closed kan.
    var isThirteenOrphans: Bool {
        readings.contains { if case .thirteenOrphans = $0 { true } else { false } }
    }

    private var readings: [Interpretation] {
        Interpretation.all(of: concealed, melds: melds, winningKind: Tile.kind(winningTile), isRon: !isTsumo)
    }

    private var tiles: [TileID] { concealed + melds.flatMap(\.tiles) }

    private func score(_ reading: Interpretation) -> Score? {
        let fu = fu(reading)
        let yakuman = yakuman(reading)
        if !yakuman.isEmpty {
            let count = yakuman.reduce(0) { $0 + $1.yakuman }
            let limits: [ScoreLimit] = [
                .yakuman, .doubleYakuman, .tripleYakuman, .quadrupleYakuman, .quintupleYakuman, .sextupleYakuman,
            ]
            return Score(
                entries: yakuman, han: 0, fu: fu, yakuman: count, limit: limits[min(count, 6) - 1],
                basePoints: 8000 * count)
        }
        let entries = yaku(reading)
        guard !entries.isEmpty else { return nil }
        let kinds = tiles.map(Tile.kind)
        func count(_ dora: [TileKind]) -> Int { dora.reduce(0) { sum, dora in sum + kinds.count { $0 == dora } } }
        let dora = count(dora)
        let redFives = rules.redFives ? tiles.count(where: Tile.isRed) : 0
        let uraDora = flags.riichi || flags.doubleRiichi ? count(uraDora) : 0
        let han = entries.reduce(0) { $0 + $1.han } + dora + redFives + uraDora
        let (basePoints, limit) = Payment.basePoints(han: han, fu: fu, rules)
        return Score(
            entries: entries, han: han, fu: fu, dora: dora, redFives: redFives, uraDora: uraDora, limit: limit,
            basePoints: basePoints)
    }

    // MARK: Yakuman

    private func yakuman(_ reading: Interpretation) -> [Score.Entry] {
        var found: [Score.Entry] = []
        func add(_ yaku: Yaku, double: Bool = false) {
            found.append(.init(yaku: yaku, yakuman: double && rules.doubleYakuman ? 2 : 1))
        }
        if flags.tenhou, melds.isEmpty { add(.tenhou) }
        if flags.chiihou, melds.isEmpty { add(.chiihou) }

        if case .thirteenOrphans(let anyOrphan) = reading {
            add(anyOrphan ? .kokushi13 : .kokushi, double: anyOrphan)
            return found
        }
        let kinds = tiles.map(Tile.kind)
        if kinds.allSatisfy(Kind.isHonor) { add(.tsuuiisou) }
        if kinds.allSatisfy(Kind.isAllGreen) { add(.ryuuiisou) }

        guard case .standard(let pair, let sets, let wait) = reading else { return found }
        if kinds.allSatisfy(Kind.isTerminal) { add(.chinroutou) }
        let triplets = sets.filter(\.isTriplet)
        if triplets.count(where: { !$0.isOpen }) == 4 {
            add(wait == .pair ? .suuankouTanki : .suuankou, double: wait == .pair)
        }
        if triplets.count(where: { Kind.isDragon($0.kind) }) == 3 { add(.daisangen) }
        let winds = triplets.count { Kind.isWind($0.kind) }
        if winds == 4 { add(.daisuushii, double: true) }
        if winds == 3, Kind.isWind(pair) { add(.shousuushii) }
        if sets.count(where: { $0.shape == .kan }) == 4 { add(.suukantsu) }

        // 1112345678999 of one suit and any tile of it
        let suit = Kind.suit(kinds[0])
        if melds.isEmpty, suit < 3, kinds.allSatisfy({ Kind.suit($0) == suit }) {
            var counts = Array(Tile.counts(concealed)[(suit * 9)..<(suit * 9 + 9)])
            let base = [3, 1, 1, 1, 1, 1, 1, 1, 3]
            if zip(counts, base).allSatisfy({ $0 >= $1 }) {
                counts[Tile.kind(winningTile) % 9] -= 1
                add(counts == base ? .junseiChuuren : .chuuren, double: counts == base)
            }
        }
        return found
    }

    // MARK: Yaku

    private func yaku(_ reading: Interpretation) -> [Score.Entry] {
        var found: [Score.Entry] = []
        func add(_ yaku: Yaku, _ han: Int) { found.append(.init(yaku: yaku, han: han)) }
        let isClosed = melds.areClosed
        let kinds = tiles.map(Tile.kind)

        if flags.doubleRiichi { add(.doubleRiichi, 2) } else if flags.riichi { add(.riichi, 1) }
        if flags.riichi || flags.doubleRiichi, flags.ippatsu { add(.ippatsu, 1) }
        if isClosed, isTsumo { add(.menzenTsumo, 1) }
        if isTsumo, flags.haitei, !flags.rinshan { add(.haitei, 1) }
        if !isTsumo, flags.houtei { add(.houtei, 1) }
        if isTsumo, flags.rinshan { add(.rinshan, 1) }
        if !isTsumo, flags.chankan { add(.chankan, 1) }

        if kinds.allSatisfy(Kind.isSimple), isClosed || rules.openTanyao { add(.tanyao, 1) }
        let hasHonors = kinds.contains(where: Kind.isHonor)
        if Set(kinds.filter { !Kind.isHonor($0) }.map(Kind.suit)).count == 1 {
            if hasHonors { add(.honitsu, isClosed ? 3 : 2) } else { add(.chinitsu, isClosed ? 6 : 5) }
        }
        let onlyOutside = kinds.allSatisfy(Kind.isTerminalOrHonor)

        guard case .standard(let pair, let sets, _) = reading else {
            if case .sevenPairs = reading {
                add(.chiitoitsu, 2)
                if onlyOutside { add(.honroutou, 2) }
            }
            return found
        }
        let runs = sets.filter { !$0.isTriplet }.map(\.kind)
        let triplets = sets.filter(\.isTriplet)

        if isPinfu(reading) { add(.pinfu, 1) }
        if isClosed {
            let twins = Dictionary(grouping: runs) { $0 }.values.reduce(0) { $0 + $1.count / 2 }
            if twins == 2 { add(.ryanpeikou, 3) } else if twins == 1 { add(.iipeikou, 1) }
        }
        for set in triplets {
            if set.kind == Kind.white { add(.haku, 1) }
            if set.kind == Kind.green { add(.hatsu, 1) }
            if set.kind == Kind.red { add(.chun, 1) }
            if set.kind == seatWind { add(.seatWind, 1) }
            if set.kind == roundWind { add(.roundWind, 1) }
        }
        if onlyOutside {
            add(.honroutou, 2)
        } else if !runs.isEmpty, Kind.isTerminalOrHonor(pair),
                  sets.allSatisfy({ $0.kinds.contains(where: Kind.isTerminalOrHonor) }) {
            if hasHonors { add(.chanta, isClosed ? 2 : 1) } else { add(.junchan, isClosed ? 3 : 2) }
        }
        for suit in 0..<3 where [0, 3, 6].allSatisfy({ runs.contains(suit * 9 + $0) }) {
            add(.ittsu, isClosed ? 2 : 1)
        }
        if (0..<7).contains(where: { n in [n, n + 9, n + 18].allSatisfy(runs.contains) }) {
            add(.sanshokuDoujun, isClosed ? 2 : 1)
        }
        let tripletKinds = triplets.map(\.kind)
        if (0..<9).contains(where: { n in [n, n + 9, n + 18].allSatisfy(tripletKinds.contains) }) {
            add(.sanshokuDoukou, 2)
        }
        if triplets.count == 4 { add(.toitoi, 2) }
        if triplets.count(where: { !$0.isOpen }) == 3 { add(.sanankou, 2) }
        if sets.count(where: { $0.shape == .kan }) == 3 { add(.sankantsu, 2) }
        if tripletKinds.count(where: Kind.isDragon) == 2, Kind.isDragon(pair) { add(.shousangen, 2) }
        return found
    }

    private func isPinfu(_ reading: Interpretation) -> Bool {
        guard case .standard(let pair, let sets, .twoSided) = reading else { return false }
        return melds.areClosed && sets.allSatisfy { $0.shape == .run }
            && !Kind.isDragon(pair) && pair != seatWind && pair != roundWind
    }

    // MARK: Fu

    private func fu(_ reading: Interpretation) -> Int {
        guard case .standard(let pair, let sets, let wait) = reading else {
            return reading == .sevenPairs ? 25 : 30
        }
        if isPinfu(reading) { return isTsumo ? 20 : 30 }
        var fu = 20
        if isTsumo { fu += 2 } else if melds.areClosed { fu += 10 }
        if Kind.isDragon(pair) { fu += 2 }
        if pair == seatWind { fu += 2 }
        if pair == roundWind { fu += 2 }
        if [.closed, .edge, .pair].contains(wait) { fu += 2 }
        for set in sets where set.isTriplet {
            fu += (Kind.isTerminalOrHonor(set.kind) ? 4 : 2) * (set.isOpen ? 1 : 2) * (set.shape == .kan ? 4 : 1)
        }
        // an open hand has at least 30
        return max((fu + 9) / 10 * 10, melds.areClosed ? 20 : 30)
    }
}

/// Who pays how much for a win.
struct Payment: Equatable {
    /// What the winner gets, without riichi sticks.
    var total: Int
    /// For a tsumo.
    var fromDealer = 0
    var fromOthers = 0

    /// - Parameter honba: the counters on the table, worth 300 points each.
    init(basePoints: Int, winnerIsDealer: Bool, isTsumo: Bool, honba: Int = 0) {
        if !isTsumo {
            total = Payment.roundedUp(basePoints * (winnerIsDealer ? 6 : 4)) + 300 * honba
            return
        }
        fromDealer = Payment.roundedUp(basePoints * 2) + 100 * honba
        fromOthers = winnerIsDealer ? fromDealer : Payment.roundedUp(basePoints) + 100 * honba
        total = winnerIsDealer ? 3 * fromOthers : fromDealer + 2 * fromOthers
    }

    static func roundedUp(_ points: Int) -> Int { (points + 99) / 100 * 100 }

    static func basePoints(han: Int, fu: Int, _ rules: RuleConfig) -> (Int, ScoreLimit?) {
        if han >= 13, rules.kazoeYakuman { return (8000, .countedYakuman) }
        if han >= 11 { return (6000, .sanbaiman) }
        if han >= 8 { return (4000, .baiman) }
        if han >= 6 { return (3000, .haneman) }
        let points = han >= 5 ? 2000 : fu << (han + 2)
        let isRoundedUp = rules.kiriageMangan && (han == 4 && fu == 30 || han == 3 && fu == 60)
        return points >= 2000 || isRoundedUp ? (2000, .mangan) : (points, nil)
    }
}
