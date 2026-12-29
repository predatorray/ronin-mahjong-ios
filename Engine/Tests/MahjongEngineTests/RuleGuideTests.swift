import Testing
@testable import MahjongEngine

struct RuleGuideTests {
    private func entry(_ yaku: Yaku, in sheet: ScoreSheet) -> HandResult.ScoredYaku? {
        guard case .win(let value) = sheet.verdict else { return nil }
        return value.win.yaku.first { $0.yaku == yaku }
    }

    @Test func everyYakuIsListedOnce() {
        #expect(RuleGuide.yaku.count == Yaku.allCases.count)
        #expect(Set(RuleGuide.yaku.map(\.yaku)) == Set(Yaku.allCases))
    }

    /// The value in the guide is what the game counts, for the example and with each of its sets called.
    @Test(arguments: RuleGuide.yaku.filter { $0.example != nil })
    func anExampleIsWorthWhatTheGuideSays(_ guide: RuleGuide.Entry) throws {
        let example = try #require(guide.example)
        let found = try #require(entry(guide.yaku, in: example))
        #expect(found.han == (example.canRiichi ? guide.han : guide.openHan))
        #expect(found.yakuman == guide.yakuman)

        var opened = example.canRiichi ? [] : [found]
        for place in [ScoreSheet.Place.chi, .pon] {
            for kind in 0..<Kind.count {
                guard let sheet = calling(place, kind, in: example), let found = entry(guide.yaku, in: sheet) else { continue }
                opened.append(found)
            }
        }
        #expect(opened.isEmpty == guide.isClosedOnly)
        #expect(opened.allSatisfy { $0.han == guide.openHan && $0.yakuman == guide.yakuman })
    }

    /// The same hand with one of its sets called. nil if it does not have the set.
    private func calling(_ place: ScoreSheet.Place, _ kind: TileKind, in example: ScoreSheet) -> ScoreSheet? {
        if place == .chi, Kind.isHonor(kind) || kind % 9 > 6 { return nil }
        var hand = example.hand.map(Tile.kind)
        for tile in place == .chi ? [kind, kind + 1, kind + 2] : [kind, kind, kind] {
            guard let i = hand.firstIndex(of: tile) else { return nil }
            hand.remove(at: i)
        }
        var sheet = ScoreSheet()
        sheet.isTsumo = example.isTsumo
        sheet.seatWind = example.seatWind
        for meld in example.melds {
            let place: ScoreSheet.Place = meld.type == .ankan ? .ankan : meld.type == .pon ? .pon : .kan
            sheet.put(Tile.kind(meld.tiles[0].t), in: place)
        }
        sheet.put(kind, in: place)
        for tile in hand + [Tile.kind(example.winningTile!)] { sheet.put(tile, in: .hand) }
        return sheet
    }

    @Test func theOthersDependOnHowTheHandIsWon() {
        func sheet(_ change: (inout ScoreSheet) -> Void) -> ScoreSheet {
            var sheet = RuleGuide.yaku.first { $0.yaku == .pinfu }!.example!
            change(&sheet)
            return sheet
        }
        let kan = RuleGuide.yaku.first { $0.yaku == .sankantsu }!.example!
        let samples: [Yaku: ScoreSheet] = [
            .riichi: sheet { $0.riichi = .single },
            .doubleRiichi: sheet { $0.riichi = .double },
            .ippatsu: sheet { $0.riichi = .single; $0[.ippatsu] = true },
            .menzenTsumo: sheet { $0.isTsumo = true },
            .haitei: sheet { $0.isTsumo = true; $0[.lastTile] = true },
            .houtei: sheet { $0[.lastTile] = true },
            .rinshan: { var sheet = kan; sheet.isTsumo = true; sheet[.kanTile] = true; return sheet }(),
            .chankan: sheet { $0[.kanTile] = true },
            .tenhou: sheet { $0.isTsumo = true; $0[.firstTurn] = true },
            .chiihou: sheet { $0.isTsumo = true; $0.seatWind = 1; $0[.firstTurn] = true },
        ]
        for guide in RuleGuide.yaku where guide.example == nil {
            let found = samples[guide.yaku].flatMap { entry(guide.yaku, in: $0) }
            #expect(found?.han == guide.han && found?.yakuman == guide.yakuman, "\(guide.yaku)")
        }
    }

    @Test(arguments: [
        (1, 30, 1000, 1500), (2, 25, 1600, 2400), (3, 60, 7700, 11600), (4, 30, 7700, 11600), (4, 40, 8000, 12000),
        (5, 30, 8000, 12000), (6, 30, 12000, 18000), (8, 30, 16000, 24000), (11, 30, 24000, 36000), (13, 30, 32000, 48000),
    ])
    func aRonIsWorth(han: Int, fu: Int, points: Int, asDealer: Int) {
        #expect(RuleGuide.ronPoints(han: han, fu: fu, isDealer: false) == points)
        #expect(RuleGuide.ronPoints(han: han, fu: fu, isDealer: true) == asDealer)
    }
}
