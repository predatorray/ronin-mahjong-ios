/// Plays by simple rules: gets closer to a ready hand by the shortest way, calls only for a hand that
/// can win, declares riichi, and discards safe tiles after somebody else has.
struct Bot: Sendable {
    var level: BotLevel
    /// 0..<1, for the mistakes of easy bots.
    var random: @Sendable () -> Double = { .random(in: 0..<1) }

    func choose(_ options: TurnOptions, _ seat: Int, in game: GameState) -> TurnAction {
        let h = game.hand!
        if options.tsumo { return .tsumo }
        let melds = h.seats[seat].melds.count
        func shanten(without positions: [Int], melds: Int) -> Int {
            Shanten.of(Tile.counts(options.hand.filter { !positions.contains($0.position) }.map(\.tile)), melds: melds)
        }
        let now = shanten(without: [], melds: melds)
        if options.kyuushu, now >= 3 { return .kyuushu }
        if h.seats[seat].riichi != nil {
            if let kan = options.ankan.first, level != .easy { return .ankan(kan) }
            return .discard(options.discards[0])
        }
        if let kan = options.ankan.first(where: { shanten(without: $0, melds: melds + 1) <= now }) { return .ankan(kan) }
        let isThreatened = !h.threats(to: seat).isEmpty
        if let kan = options.kakan.first, !isThreatened { return .kakan(kan) }

        let discards = game.evaluatedDiscards(options, seat)
        let fastest = pick(discards, defend: false)
        let defend = isThreatened && fastest.shanten >= (level == .hard ? 1 : 2)

        if !options.riichi.isEmpty, level == .easy ? random() < 0.6 : !defend {
            let tiles = options.hand.filter { options.riichi.contains($0.position) }
            let ready = discards.filter { discard in tiles.contains { Tile.kind($0.tile) == discard.kind } }
            if let best = ready.max(by: { $0.useful < $1.useful }), best.useful > 0 {
                return .discard(tiles.first { Tile.kind($0.tile) == best.kind }!.position, riichi: true)
            }
        }
        return .discard((defend ? pick(discards, defend: true) : fastest).position)
    }

    private func pick(_ discards: [DiscardValue], defend: Bool) -> DiscardValue {
        func order(_ d: DiscardValue) -> (Int, Int, Int, Int, Int) {
            (defend ? -d.safety : 0, d.shanten, -d.useful, d.value, Kind.isTerminalOrHonor(d.kind) ? 0 : 1)
        }
        let best = discards.sorted { order($0) < order($1) }
        if level == .easy, random() < 0.3 { return best[Int(random() * Double(min(3, best.count)))] }
        return best[0]
    }

    func choose(_ options: CallOptions, _ seat: Int, in game: GameState) -> CallAction {
        if options.ron { return .ron }
        let h = game.hand!
        if !h.threats(to: seat).isEmpty, level != .easy { return .pass }
        let called = Tile.kind(options.tile)
        let melds = h.seats[seat].melds
        func isValuable(_ kind: TileKind) -> Bool { game.isYakuhai(kind, for: seat) }
        if let pon = options.pon.first, isValuable(called) { return .pon(pon) }
        guard level != .easy else { return .pass }

        // the hand must be able to win although it is open
        let hasYakuhai = melds.contains { $0.kind != .chi && isValuable($0.lowest) }
        let isTanyao = game.rules.openTanyao && Kind.isSimple(called)
            && (options.hand.map(\.tile) + melds.flatMap(\.tiles)).allSatisfy { Kind.isSimple(Tile.kind($0)) }
        guard hasYakuhai || isTanyao else { return .pass }
        let now = Shanten.of(Tile.counts(options.hand.map(\.tile)), melds: melds.count)
        func helps(_ positions: [Int]) -> Bool { options.shanten(after: positions, melds: melds.count) < now }
        if let pon = options.pon.first(where: helps) { return .pon(pon) }
        if let chi = options.chi.first(where: helps) { return .chi(chi) }
        return .pass
    }
}

/// What speaks for and against a discard.
struct DiscardValue {
    var position: Int
    var kind: TileKind
    /// Of the hand after the discard.
    var shanten: Int
    /// How many tiles would then bring it closer to winning.
    var useful: Int
    /// 100 = nobody who has declared riichi can win on it.
    var safety: Int
    /// What the hand loses with it: dora, yakuhai.
    var value: Int
}

extension CallOptions {
    /// The best shanten after calling with these tiles and discarding another.
    func shanten(after positions: [Int], melds: Int) -> Int {
        var counts = Tile.counts(hand.filter { !positions.contains($0.position) }.map(\.tile))
        return counts.indices.filter { counts[$0] > 0 }.map { kind in
            counts[kind] -= 1
            defer { counts[kind] += 1 }
            return Shanten.of(counts, melds: melds + 1)
        }.min() ?? 8
    }
}

extension HandState {
    /// The other players who have declared riichi.
    func threats(to seat: Int) -> [Int] {
        seats.indices.filter { $0 != seat && seats[$0].hasRiichi }
    }

    /// How many copies of each kind a player sees: in the own hand and on the table.
    func visibleTiles(with hand: [HeldTile]) -> [Int] {
        let tiles = hand.map(\.tile) + doraIndicators + seats.flatMap { seat in
            seat.discards.filter { $0.calledBy == nil }.map(\.tile) + seat.melds.flatMap(\.tiles)
        }
        return Tile.counts(tiles).map { min($0, 4) }
    }

    /// How unlikely it is that a player with riichi wins on this kind, from 0 to 100.
    func safety(of kind: TileKind, against threat: Int, visible: [Int]) -> Int {
        // their own discards, and what others have discarded since, cannot be won on
        var safe = Set(seats[threat].discards.map { Tile.kind($0.tile) })
        if let riichi = seats[threat].riichi {
            let declaration = seats[threat].discards[riichi.discard].position
            for discard in seats.flatMap(\.discards) where discard.position != declaration { safe.insert(Tile.kind(discard.tile)) }
        }
        if safe.contains(kind) { return 100 }
        if Kind.isHonor(kind) { return visible[kind] >= 3 ? 95 : visible[kind] == 2 ? 75 : 45 }
        // 4 is safer when 1 and 7 are safe (suji)
        let number = kind % 9 + 1
        let suji = [-3, 3].filter { (1...9).contains(number + $0) }.map { safe.contains(kind + $0) }
        let isOutside = number == 1 || number == 9
        if suji.allSatisfy({ $0 }) { return isOutside ? 70 : 60 }
        if suji.contains(true) { return 35 }
        return isOutside ? 25 : number == 2 || number == 8 ? 15 : 0
    }
}

extension GameState {
    /// Whether three of a kind are a yaku for the player.
    func isYakuhai(_ kind: TileKind, for seat: Int) -> Bool {
        Kind.isDragon(kind) || kind == hand!.wind(of: seat) || kind == Kind.east + roundWind
    }

    /// One entry for each tile that looks different.
    func evaluatedDiscards(_ options: TurnOptions, _ seat: Int) -> [DiscardValue] {
        let h = hand!
        let visible = h.visibleTiles(with: options.hand)
        let threats = h.threats(to: seat)
        let dora = h.dora
        var counts = Tile.counts(options.hand.map(\.tile))
        var seen: Set<[Int]> = []
        return options.discards.compactMap { position in
            let tile = options.hand.first { $0.position == position }!.tile
            let kind = Tile.kind(tile)
            guard seen.insert([kind, Tile.isRed(tile) ? 1 : 0]).inserted else { return nil }
            counts[kind] -= 1
            defer { counts[kind] += 1 }
            let after = Shanten.usefulTiles(counts, melds: h.seats[seat].melds.count, visible: visible)
            return DiscardValue(
                position: position, kind: kind, shanten: after.shanten, useful: after.count,
                safety: threats.map { h.safety(of: kind, against: $0, visible: visible) }.min() ?? 100,
                value: dora.count { $0 == kind } * 3 + (Tile.isRed(tile) ? 3 : 0)
                    + (isYakuhai(kind, for: seat) ? 1 : 0) + (Kind.isSimple(kind) ? 1 : 0))
        }
    }
}
