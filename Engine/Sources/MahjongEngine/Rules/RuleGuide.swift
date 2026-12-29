/// What the app shows to somebody who wants to look up the rules. The tests compare it with what the
/// game really counts.
public enum RuleGuide {
    /// A yaku, what it is worth, and a hand that has it.
    public struct Entry: Identifiable, Sendable {
        public var yaku: Yaku
        /// In a closed hand. 0 for a yakuman.
        public var han = 0
        /// After calling tiles.
        public var openHan = 0
        /// How many yakuman it counts as, 0 for anything else.
        public var yakuman = 0
        public var isClosedOnly = false
        /// nil if it does not depend on the tiles.
        public var example: ScoreSheet?

        public var id: Yaku { yaku }
    }

    /// Every yaku once, the cheapest first.
    public static let yaku: [Entry] = [
        closed(.riichi, 1),
        closed(.ippatsu, 1),
        closed(.menzenTsumo, 1),
        closed(.pinfu, 1, hand("234567m67p34599s8p")),
        han(.tanyao, 1, hand("234m444678p3367s8s")),
        closed(.iipeikou, 1, hand("223344m567p8999s7s")),
        han(.haku, 1, hand("123m456p7899s555z9s")),
        han(.hatsu, 1, hand("123m456p7899s666z9s")),
        han(.chun, 1, hand("123m456p7899s777z9s")),
        han(.seatWind, 1, hand("123m456p7899s222z9s", seatWind: 1)),
        han(.roundWind, 1, hand("123m456p7899s111z9s", seatWind: 1)),
        han(.haitei, 1),
        han(.houtei, 1),
        han(.rinshan, 1),
        han(.chankan, 1),

        closed(.doubleRiichi, 2),
        closed(.chiitoitsu, 2, hand("1188m4477p2299s6z6z")),
        han(.sanshokuDoujun, 2, open: 1, hand("234m234678p2355s4s")),
        han(.ittsu, 2, open: 1, hand("123456789m55p67s8s")),
        han(.chanta, 2, open: 1, hand("123m789p12399s44z9s")),
        han(.toitoi, 2, hand("22m55599p2m", melds: [(.pon, "3m"), (.pon, "8s")])),
        han(.sanankou, 2, hand("2227m555p345999s7m")),
        han(.sanshokuDoukou, 2, hand("33388m333p33567s3s")),
        han(.sankantsu, 2, hand("56m44s7m", melds: [(.ankan, "1p"), (.kan, "7s"), (.ankan, "9m")])),
        han(.shousangen, 2, hand("234m67p55566677z8p")),
        han(.honroutou, 2, hand("111m99p22244z9p", melds: [(.pon, "9s")])),

        han(.honitsu, 3, open: 2, hand("23456799m11333z9m")),
        han(.junchan, 3, open: 2, hand("123789m12399p78s9s")),
        closed(.ryanpeikou, 3, hand("223344m667788p5s5s")),

        han(.chinitsu, 6, open: 5, hand("1222334567899p9p")),

        yakuman(.kokushi, closedOnly: true, hand("19m19p19s1234566z7z")),
        yakuman(.suuankou, closedOnly: true, hand("222m555p77799s33z9s", isTsumo: true)),
        yakuman(.daisangen, hand("23m99p555666777z4m")),
        yakuman(.shousuushii, hand("56p11122233344z7p")),
        yakuman(.tsuuiisou, hand("1112225556677z6z")),
        yakuman(.chinroutou, hand("111999m11199p99s9p")),
        yakuman(.ryuuiisou, hand("22334466688s66z8s")),
        yakuman(.chuuren, closedOnly: true, hand("1122345678999p1p")),
        yakuman(.suukantsu, hand("6p6p", melds: [(.kan, "3m"), (.ankan, "7p"), (.kan, "8s"), (.ankan, "2z")])),
        yakuman(.tenhou, closedOnly: true),
        yakuman(.chiihou, closedOnly: true),
        yakuman(.kokushi13, times: 2, closedOnly: true, hand("19m19p19s1234567z1m")),
        yakuman(.suuankouTanki, times: 2, closedOnly: true, hand("222m555p777999s3z3z")),
        yakuman(.daisuushii, times: 2, hand("55m11122233344z4z")),
        yakuman(.junseiChuuren, times: 2, closedOnly: true, hand("1112345678999p5p")),
    ]

    /// What the winner gets for a ron, without honba. From 5 han on, the fu do not matter.
    public static func ronPoints(han: Int, fu: Int = 30, isDealer: Bool) -> Int {
        let (basePoints, _) = Payment.basePoints(han: han, fu: fu, RuleConfig())
        return Payment(basePoints: basePoints, winnerIsDealer: isDealer, isTsumo: false).total
    }

    // MARK: Entries

    private static func han(_ yaku: Yaku, _ han: Int, open: Int? = nil, _ example: ScoreSheet? = nil) -> Entry {
        Entry(yaku: yaku, han: han, openHan: open ?? han, example: example)
    }

    private static func closed(_ yaku: Yaku, _ han: Int, _ example: ScoreSheet? = nil) -> Entry {
        Entry(yaku: yaku, han: han, isClosedOnly: true, example: example)
    }

    private static func yakuman(
        _ yaku: Yaku, times count: Int = 1, closedOnly: Bool = false, _ example: ScoreSheet? = nil
    ) -> Entry {
        Entry(yaku: yaku, yakuman: count, isClosedOnly: closedOnly, example: example)
    }

    /// - Parameters:
    ///   - notation: such as "123m5p11z". The last tile is the winning one.
    ///   - melds: a tile of each, for a run the lowest.
    private static func hand(
        _ notation: String, melds: [(ScoreSheet.Place, String)] = [], isTsumo: Bool = false, seatWind: Int = 0
    ) -> ScoreSheet {
        var sheet = ScoreSheet()
        for (place, tile) in melds { sheet.put(kinds(tile)[0], in: place) }
        for kind in kinds(notation) { sheet.put(kind, in: .hand) }
        sheet.isTsumo = isTsumo
        sheet.seatWind = seatWind
        return sheet
    }

    private static func kinds(_ notation: String) -> [TileKind] {
        var kinds: [TileKind] = []
        var digits: [Int] = []
        for character in notation {
            if let digit = character.wholeNumberValue {
                digits.append(digit)
            } else if let suit = ["m", "p", "s", "z"].firstIndex(of: character) {
                kinds += digits.map { suit * 9 + $0 - 1 }
                digits = []
            }
        }
        return kinds
    }
}
