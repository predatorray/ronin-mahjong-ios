import Testing
@testable import MahjongEngine

extension ScoreSheet {
    fileprivate mutating func put(_ notation: String, in place: Place = .hand) {
        for tile in tiles(notation) { put(Tile.kind(tile), isRed: Tile.isRed(tile), in: place) }
    }

    fileprivate init(_ hand: String, melds: [(Place, String)] = []) {
        self.init()
        for (place, tile) in melds { put(tile, in: place) }
        put(hand)
    }

    fileprivate var value: Value? { if case .win(let value) = verdict { value } else { nil } }
    fileprivate var yaku: Set<Yaku> { Set(value?.win.yaku.map(\.yaku) ?? []) }
}

struct ScoreSheetTests {
    @Test func aHandIsScored() throws {
        var sheet = ScoreSheet("234m406p678s2288s3m")
        sheet.riichi = .single
        sheet.put("1m", in: .dora)
        #expect(sheet.verdict == .notWinning)

        sheet.takeBack(from: .hand)
        sheet.takeBack(from: .hand)
        #expect(sheet.verdict == .incomplete(2))
        sheet.put("8s3m")
        #expect(sheet.verdict == .notWinning)

        sheet.clear()
        #expect(sheet.isEmpty && sheet.riichi == .none)
        sheet.seatWind = 1
        sheet.riichi = .single
        sheet.put("234m406p67822s34p2p")
        sheet.put("1m", in: .dora)
        let value = try #require(sheet.value)
        // riichi, pinfu, tanyao, a dora and a red five
        #expect(sheet.yaku == [.riichi, .pinfu, .tanyao])
        #expect((value.win.han, value.win.fu, value.win.dora, value.win.aka) == (5, 30, 1, 1))
        #expect((value.win.limit, value.win.points) == (.mangan, 8000))
        #expect(value.win.winTile == tiles("2p")[0] + 1)
        #expect(value.win.hand.count == 13 && !value.win.hand.contains(value.win.winTile))
    }

    @Test func aTsumoIsPaidByEverybody() throws {
        var sheet = ScoreSheet("234m456p67822s34p2p")
        sheet.isTsumo = true
        sheet.honba = 1
        // as the dealer
        var value = try #require(sheet.value)
        #expect((value.win.points, value.fromDealer, value.fromOthers) == (4200, 1400, 1400))
        sheet.seatWind = 2
        value = try #require(sheet.value)
        #expect((value.win.points, value.fromDealer, value.fromOthers) == (3000, 1400, 800))
        #expect(value.win.from == nil)
    }

    @Test func theWinningTileCanBeChosen() throws {
        var sheet = ScoreSheet("123m456p789s1122z3z")
        sheet.takeBack(from: .hand)
        sheet.put("1z")
        #expect(sheet.yaku == [.seatWind, .roundWind])
        #expect(sheet.value?.win.fu == 40)
        // a pinfu wait does not help a hand with honors, but an edge gives fu
        let three = try #require(sheet.hand.first { Tile.kind($0) == kind("3m") })
        sheet.win(on: three)
        #expect(sheet.winningTile == three)
        #expect(sheet.value?.win.winTile == three)
        #expect(sheet.hand.count == 13)
    }

    @Test func meldsAreLaidOut() throws {
        var sheet = ScoreSheet("22s45m6m", melds: [(.chi, "7p"), (.pon, "5z"), (.ankan, "5s")])
        #expect(sheet.melds.map(\.type) == [.chi, .pon, .ankan])
        #expect(sheet.melds[0].tiles.map { Tile.kind($0.t) } == kinds("789p"))
        #expect(sheet.melds[0].tiles.map(\.sideways) == [true, false, false])
        // the red five shows
        #expect(sheet.melds[2].tiles.map(\.faceDown) == [true, false, false, true])
        #expect(sheet.melds[2].tiles.contains { Tile.isRed($0.t) && !$0.faceDown })
        #expect(sheet.yaku == [.haku])
        #expect(sheet.value?.win.aka == 1)

        sheet.riichi = .double
        #expect(sheet.riichi == .none && !sheet.canRiichi)
        sheet.removeMeld(at: 0)
        #expect(sheet.verdict == .incomplete(3))
        #expect(!sheet.canPut(kind("5s"), in: .hand))
    }

    @Test func aRunCanHaveTheRedFive() {
        var sheet = ScoreSheet("22s", melds: [(.chi, "3m"), (.chi, "6m"), (.pon, "5p")])
        #expect(sheet.hasRedFive(meld: 0) == false)
        #expect(sheet.hasRedFive(meld: 1) == nil)
        sheet.switchRedFive(meld: 0)
        #expect(sheet.hasRedFive(meld: 0) == true)
        #expect(Set(sheet.melds[0].tiles.map(\.t)).contains(where: Tile.isRed))
        sheet.switchRedFive(meld: 0)
        #expect(sheet.hasRedFive(meld: 0) == false)
        sheet.switchRedFive(meld: 2)
        #expect(sheet.hasRedFive(meld: 2) == true)
        #expect(sheet.melds[2].tiles.count == 3)
        #expect(sheet.melds[2].tiles[0].sideways)
        // the red one goes into a run when it is the only one left
        sheet = ScoreSheet("555m", melds: [])
        sheet.put("3m", in: .chi)
        #expect(sheet.melds.first?.tiles.contains { Tile.isRed($0.t) } == true)
    }

    @Test func onlyTilesOfTheGameFit() {
        var sheet = ScoreSheet("1111m")
        #expect(!sheet.canPut(kind("1m"), in: .hand) && !sheet.canPut(kind("1m"), in: .dora) && !sheet.canPut(kind("1m"), in: .chi))
        #expect(!sheet.canPut(kind("8m"), in: .chi) && !sheet.canPut(kind("1z"), in: .chi))
        // three plain fives and a red one
        sheet.put("555p")
        #expect(!sheet.canPut(kind("5p"), in: .hand) && sheet.canPut(kind("5p"), isRed: true, in: .hand))
        #expect(!sheet.canPut(kind("4p"), isRed: true, in: .hand))
        sheet.rules.redFives = false
        #expect(sheet.canPut(kind("5p"), in: .hand) && !sheet.canPut(kind("5p"), isRed: true, in: .hand))
        sheet.put("22334z")
        // 12 tiles: no room for a meld
        #expect(sheet.canPut(kind("9s"), in: .hand) && !sheet.canPut(kind("9s"), in: .pon))
        sheet.put("99s")
        #expect(!sheet.canPut(kind("9s"), in: .hand) && sheet.canPut(kind("9s"), in: .dora))
        sheet.put("67899s", in: .dora)
        #expect(!sheet.canPut(kind("1s"), in: .dora) && sheet.canPut(kind("1s"), in: .ura))
    }

    @Test func circumstancesFitTogether() {
        // no yaku without them
        var sheet = ScoreSheet("22s45m6m", melds: [(.chi, "7p"), (.pon, "9s"), (.kan, "2z")])
        #expect(sheet.verdict == .noYaku)
        sheet[.lastTile] = true
        #expect(sheet.yaku == [.houtei])
        sheet[.kanTile] = true
        #expect(sheet.yaku == [.chankan] && !sheet[.lastTile])
        sheet.isTsumo = true
        #expect(sheet.yaku == [.rinshan])
        sheet[.lastTile] = true
        #expect(sheet.yaku == [.haitei] && !sheet[.kanTile])
        #expect(!sheet.allows(.ippatsu) && !sheet.allows(.firstTurn))
        // nobody else can make a kan with a tile that this hand has twice
        sheet.isTsumo = false
        sheet.win(on: sheet.hand.first { Tile.kind($0) == kind("2s") }!)
        #expect(!sheet.allows(.kanTile))

        sheet = ScoreSheet("123m456p789s11222z")
        sheet.isTsumo = true
        #expect(sheet.allows(.firstTurn) && !sheet.allows(.kanTile))
        sheet[.firstTurn] = true
        #expect(sheet.yaku == [.tenhou])
        sheet.seatWind = 3
        #expect(sheet.yaku == [.chiihou])
        #expect(sheet.value?.win.points == 32000)
        sheet.riichi = .double
        sheet[.ippatsu] = true
        #expect(sheet.yaku == [.doubleRiichi, .ippatsu, .menzenTsumo])
    }

    @Test func houseRulesCount() {
        var sheet = ScoreSheet("22s45m6m", melds: [(.chi, "6p"), (.pon, "4s"), (.chi, "2p")])
        #expect(sheet.yaku == [.tanyao])
        sheet.rules.openTanyao = false
        #expect(sheet.verdict == .noYaku)
        sheet = ScoreSheet("1133m2244p5566s7z7z")
        #expect(sheet.value?.win.points == 2400)
    }

    @Test func uraDoraNeedsRiichi() {
        var sheet = ScoreSheet("234m456p67822s34p2p")
        sheet.put("1s", in: .ura)
        #expect(sheet.value?.win.ura == 0)
        sheet.riichi = .single
        #expect(sheet.value?.win.ura == 2)
    }
}
