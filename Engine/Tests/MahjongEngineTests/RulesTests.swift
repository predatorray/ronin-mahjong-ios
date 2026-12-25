import Testing
@testable import MahjongEngine

struct RulesTests {
    @Test(arguments: [
        ("123m456p789s1122z", 0, "12z"),
        ("1112345678999m", 0, "123456789m"),
        ("19m19p19s1234567z", 0, "19m19p19s1234567z"),
        ("19m19p199s123456z", 0, "7z"),
        ("1133m2244p5566s7z", 0, "7z"),
        ("2345m", 3, "25m"),
        // the only tile that would complete it is used up
        ("1111m222333444p", 0, ""),
        ("147m258p369s1234z", 0, ""),
    ])
    func aHandWaitsFor(hand: String, melds: Int, waits: String) {
        #expect(Shanten.waits(Tile.counts(tiles(hand)), melds: melds) == kinds(waits))
    }

    @Test(arguments: [
        ("123m456p789s11122z", 0, -1), ("123m456p789s1122z", 0, 0), ("123m456p789s1234z", 0, 2),
        ("147m258p369s1234z", 0, 6), ("1122m3344p5566s7z", 0, 0), ("19m19p19s1234567z", 0, 0), ("123m45p", 3, 0),
    ])
    func aHandIsStepsAway(hand: String, melds: Int, steps: Int) {
        #expect(Shanten.of(Tile.counts(tiles(hand)), melds: melds) == steps)
    }

    struct Win: CustomTestStringConvertible, Sendable {
        /// The last tile is the winning one.
        var hand: String
        var melds: [(MeldKind, String)] = []
        var tsumo = false
        var flags = WinFlags()
        var dora = ""
        var ura = ""
        var yaku: Set<Yaku>
        var han = 0
        var fu: Int
        var limit: ScoreLimit?
        var testDescription: String { "\(hand) \(melds.map(\.1).joined(separator: " "))" }
    }

    /// The round and the player's seat are east.
    @Test(arguments: [
        Win(hand: "234m456p678s2288s3m", flags: .init(riichi: true), yaku: [], fu: 0),
        Win(hand: "234m456p67822s34p2p", yaku: [.pinfu, .tanyao], han: 2, fu: 30),
        Win(hand: "234m456p67822s34p2p", tsumo: true, yaku: [.menzenTsumo, .pinfu, .tanyao], han: 3, fu: 20),
        Win(hand: "456p11s23m1m", melds: [(.chi, "789p"), (.chi, "234s")], yaku: [], fu: 0),
        Win(hand: "123m123m78999p12s3s", flags: .init(riichi: true, ippatsu: true), dora: "9p", ura: "1m",
            yaku: [.riichi, .ippatsu, .iipeikou, .junchan], han: 11, fu: 40, limit: .sanbaiman),
        Win(hand: "112233m445566p7s7s", yaku: [.ryanpeikou], han: 3, fu: 40),
        Win(hand: "1133m2244p5566s7z7z", yaku: [.chiitoitsu], han: 2, fu: 25),
        Win(hand: "123456789m11s23p1p", yaku: [.pinfu, .ittsu], han: 3, fu: 30),
        Win(hand: "234m234p23422s67s8s", yaku: [.pinfu, .tanyao, .sanshokuDoujun], han: 4, fu: 30),
        Win(hand: "23422s67s8s", melds: [(.chi, "234m"), (.chi, "234p")], yaku: [.tanyao, .sanshokuDoujun], han: 2, fu: 30),
        Win(hand: "22s45m6m", melds: [(.pon, "111z"), (.pon, "555z"), (.chi, "789p")],
            yaku: [.haku, .seatWind, .roundWind], han: 3, fu: 30),
        Win(hand: "222m333p44s88m8m", melds: [(.pon, "777s")], yaku: [.tanyao, .toitoi], han: 3, fu: 40),
        Win(hand: "123m340m789m11z66m6m", dora: "1z", yaku: [.honitsu], han: 6, fu: 40, limit: .haneman),
        Win(hand: "2244555666778m3m", yaku: [.pinfu, .tanyao, .chinitsu], han: 8, fu: 30, limit: .baiman),
        // yakuman
        Win(hand: "19m19p19s1234567z1z", yaku: [.kokushi13], fu: 30, limit: .doubleYakuman),
        Win(hand: "222m333p444s5566s5s", tsumo: true, yaku: [.suuankou], fu: 40, limit: .yakuman),
        Win(hand: "222m333p444s555s6s6s", yaku: [.suuankouTanki], fu: 50, limit: .doubleYakuman),
        Win(hand: "123m1s1s", melds: [(.pon, "555z"), (.pon, "666z"), (.pon, "777z")], yaku: [.daisangen], fu: 40, limit: .yakuman),
        Win(hand: "1112345678999s5s", yaku: [.junseiChuuren], fu: 50, limit: .doubleYakuman),
        Win(hand: "22334466888s66z6z", yaku: [.ryuuiisou], fu: 40, limit: .yakuman),
        Win(hand: "5z5z", melds: [(.ankan, "1111z"), (.ankan, "2222z"), (.kakan, "3333z"), (.daiminkan, "4444z")],
            yaku: [.tsuuiisou, .daisuushii, .suukantsu], fu: 120, limit: .quadrupleYakuman),
    ])
    func aHandIsWorth(win: Win) {
        var box = TileBox()
        let concealed = box.take(win.hand)
        let melds = win.melds.map { kind, notation in
            DeclaredMeld(kind: kind, positions: [], tiles: box.take(notation))
        }
        let score = WinningHand(
            concealed: concealed, melds: melds, winningTile: concealed.last!, isTsumo: win.tsumo, flags: win.flags,
            dora: kinds(win.dora), uraDora: kinds(win.ura)
        ).score()
        #expect(Set(score?.entries.map(\.yaku) ?? []) == win.yaku)
        #expect(score?.han ?? 0 == win.han)
        #expect(score?.fu ?? 0 == win.fu)
        #expect(score?.limit == win.limit)
    }

    @Test func aWinIsPaidFor() {
        func payment(_ han: Int, _ fu: Int, dealer: Bool, tsumo: Bool, honba: Int = 0) -> Payment {
            Payment(
                basePoints: Payment.basePoints(han: han, fu: fu, RuleConfig()).0, winnerIsDealer: dealer, isTsumo: tsumo,
                honba: honba)
        }
        #expect(payment(1, 30, dealer: false, tsumo: false).total == 1000)
        #expect(payment(3, 30, dealer: true, tsumo: false, honba: 2).total == 6400)
        #expect(payment(4, 30, dealer: false, tsumo: false).total == 7700)
        #expect(payment(5, 30, dealer: false, tsumo: false).total == 8000)
        let tsumo = payment(3, 30, dealer: false, tsumo: true, honba: 1)
        #expect((tsumo.fromDealer, tsumo.fromOthers, tsumo.total) == (2100, 1100, 4300))
        let dealers = payment(2, 30, dealer: true, tsumo: true)
        #expect((dealers.fromOthers, dealers.total) == (1000, 3000))
    }
}
