import Foundation

// The steps of a hand that do not depend on the rest of the game.

extension HandState {
    // MARK: The deck

    /// The next player has shuffled or locked the deck. What is in it shows at the end.
    mutating func pass(on deck: [Card]) throws {
        guard deck.count == Tile.count, deck.allSatisfy({ $0.rawValue.count == Card.size }) else {
            throw Rejection("bad deck")
        }
        decks.append(deck)
    }

    mutating func deal() {
        for i in 0..<4 { seats[(dealer + i) % 4].tiles = Array(i * 13..<(i + 1) * 13) }
        flipDora()
        draw(dealer)
    }

    func isGenuine(_ key: TileKey, at position: Int, of seat: Int) -> Bool {
        fingerprints[seat].indices.contains(position) && key.fingerprint(at: position) == fingerprints[seat][position]
    }

    /// Takes the four layers of encryption off a tile. nil if a key is missing, or if it is no tile.
    /// - Parameter own: the last key, before it is published.
    func decrypt(_ position: Int, with own: TileKey? = nil) -> TileID? {
        var card = deck[position]
        for key in keys[position] {
            guard let key = key ?? own else { return nil }
            card = card.multiplied(by: key)
        }
        return Card.tiles.firstIndex(of: card)
    }

    /// Whether the player who holds a tile can see it.
    func isReadable(_ position: Int, by seat: Int) -> Bool {
        keys[position].indices.allSatisfy { $0 == seat || keys[position][$0] != nil }
    }

    /// The tiles that a player owes the others a key to.
    func owedKeys(of seat: Int) -> [Int] {
        guard isPlaying else { return [] }
        let held = seats.indices.filter { $0 != seat }.flatMap { seats[$0].tiles }
        return (held + revealing).filter { keys[$0][seat] == nil }.sorted()
    }

    mutating func give(_ shares: [KeyShare], from seat: Int) throws {
        // the hand can have ended in the meantime
        guard isPlaying || !isDealt else { return }
        let owed = Set(owedKeys(of: seat))
        guard !shares.isEmpty, shares.allSatisfy({ owed.contains($0.position) }) else { throw Rejection("no such key wanted") }
        for share in shares { try note(share, of: seat) }
        for position in revealing.sorted() where keys[position].allSatisfy({ $0 != nil }) {
            revealing.remove(position)
            faces[position] = decrypt(position)
            if faces[position] == nil { end(.draw(.tampered)) }
        }
    }

    private mutating func note(_ share: KeyShare, of seat: Int) throws {
        guard isGenuine(share.key, at: share.position, of: seat) else { throw Rejection("wrong key") }
        keys[share.position][seat] = share.key
    }

    /// A player shows a tile, which everybody else has given their key to.
    mutating func open(_ share: KeyShare, of seat: Int) throws -> TileID {
        guard isDealt, faces.indices.contains(share.position) else { throw Rejection("no such tile") }
        if let face = faces[share.position] { return face }
        try note(share, of: seat)
        guard let tile = decrypt(share.position) else { throw Rejection("not a tile") }
        faces[share.position] = tile
        return tile
    }

    /// The same for several tiles, which have to be exactly those at the expected positions.
    mutating func open(_ shares: [KeyShare], of seat: Int, expected: [Int]) throws -> [TileID] {
        guard shares.map(\.position).sorted() == expected.sorted() else { throw Rejection("not the right tiles") }
        return try shares.map { try open($0, of: seat) }
    }

    /// A player shows cards that cannot be in a proper deck, which ends the hand.
    mutating func complain(about shares: [KeyShare], _ seat: Int) throws {
        guard isPlaying, shares.allSatisfy({ seats[seat].tiles.contains($0.position) && isReadable($0.position, by: seat) })
        else { throw Rejection("nothing to complain about") }
        for share in shares {
            try note(share, of: seat)
            faces[share.position] = decrypt(share.position)
        }
        guard hasDoubles || shares.contains(where: { faces[$0.position] == nil }) else { throw Rejection("proper tiles") }
        end(.draw(.tampered))
    }

    /// Whether a tile has turned up twice.
    var hasDoubles: Bool {
        let known = faces.compactMap { $0 }
        return Set(known).count < known.count
    }

    /// Repeats what everybody did with the deck, in the same order, and opens all tiles.
    ///
    /// What a player got from the one before is known to be right when it is that player's turn. So
    /// nobody can get the blame for what somebody else has done.
    /// - Returns: The first who did something else, or gave a wrong seed.
    func audit(_ seats: [SeatKeys]) -> (culprit: Int?, faces: [TileID]) {
        var tiles = Array(Card.tiles.indices)
        var deck = Card.tiles
        for (seat, keys) in seats.enumerated() {
            let hidden = Dictionary(uniqueKeysWithValues: zip(keys.hide(deck), tiles))
            deck = decks[seat]
            tiles = deck.compactMap { hidden[$0] }
            guard Set(tiles).count == Tile.count else { return (seat, []) }
        }
        for (seat, keys) in seats.enumerated() {
            guard keys.fingerprints == fingerprints[seat], keys.hasLocked(deck, into: decks[4 + seat]) else { return (seat, []) }
            deck = decks[4 + seat]
        }
        return (nil, tiles)
    }

    // MARK: Drawing

    mutating func flipDora() {
        let position = Wall.doraIndicators + doraCount
        doraCount += 1
        if faces[position] == nil { revealing.insert(position) }
    }

    mutating func draw(_ seat: Int) {
        nextDraw += 1
        drew(nextDraw - 1, seat, afterKan: false)
    }

    private mutating func drew(_ position: Int, _ seat: Int, afterKan: Bool) {
        seats[seat].tiles.append(position)
        drawn = position
        drewAfterKan = afterKan
        turn = seat
        step = .turn
        forbidden = []
    }

    // MARK: Winning

    func isFirstTurn(of seat: Int) -> Bool { !isInterrupted && seats[seat].discards.isEmpty }

    func waits(of concealed: [TileID], _ seat: Int) -> [TileKind] {
        Shanten.waits(Tile.counts(concealed), melds: seats[seat].melds.count)
    }

    /// Whether the player may not win on others' tiles, because one of the winning tiles is among the
    /// own discards, or was passed on.
    func isFuriten(_ seat: Int, _ concealed: [TileID]) -> Bool {
        let own = seats[seat]
        return waits(of: concealed, seat).contains { kind in
            own.passed.contains(kind) || own.riichi != nil && own.passedInRiichi.contains(kind)
                || own.discards.contains { Tile.kind($0.tile) == kind }
        }
    }

    func winFlags(_ seat: Int, isTsumo: Bool, on window: CallWindow? = nil) -> WinFlags {
        let riichi = seats[seat].riichi.flatMap { $0.isAccepted ? $0 : nil }
        let isFirst = isTsumo && isFirstTurn(of: seat)
        return WinFlags(
            riichi: riichi != nil,
            doubleRiichi: riichi?.isDouble ?? false,
            ippatsu: riichi?.ippatsu ?? false,
            haitei: isTsumo && !drewAfterKan && tilesLeft == 0,
            houtei: window?.source == .discard && window!.isLast,
            rinshan: isTsumo && drewAfterKan,
            chankan: window != nil && window!.source != .discard,
            tenhou: isFirst && seat == dealer,
            chiihou: isFirst && seat != dealer)
    }

    func ron(_ seat: Int, _ window: CallWindow) -> WinRecord {
        WinRecord(
            seat: seat, from: window.from, tiles: seats[seat].tiles + [window.position], winningTile: window.tile,
            flags: winFlags(seat, isTsumo: false, on: window))
    }

    mutating func end(_ ending: Ending) {
        self.ending = ending
        window = nil
        pendingMeld = nil
        step = .audit
    }

    /// The wins of a player do not count, those of others do.
    mutating func dropWins(of seat: Int, instead reason: DrawReason) {
        guard case .wins(let wins) = ending else {
            if reason == .tampered { ending = .draw(reason) }
            return
        }
        let others = wins.filter { $0.seat != seat }
        ending = others.isEmpty ? .draw(reason) : .wins(others)
    }

    /// The reason to abort the hand after a discard, if there is one.
    var abortion: DrawReason? {
        let firsts = seats.compactMap { $0.discards.count == 1 ? Tile.kind($0.discards[0].tile) : nil }
        if !isInterrupted, firsts.count == 4, Kind.isWind(firsts[0]), Set(firsts).count == 1 { return .suufon }
        if seats.allSatisfy(\.hasRiichi) { return .suucha }
        if kanCount == 4, seats.allSatisfy({ $0.kanCount < 4 }) { return .suukaikan }
        return nil
    }

    // MARK: Kans and calls

    var canKan: Bool { kanCount < 4 && tilesLeft > 0 }

    mutating func open(_ window: CallWindow) {
        self.window = window
        step = .calls
    }

    mutating func ankan(_ seat: Int, _ shares: [KeyShare]) throws {
        guard step == .turn, turn == seat, canKan else { throw Rejection("no kan now") }
        let positions = shares.map(\.position)
        guard Set(positions).count == 4, positions.count == 4, Set(positions).isSubset(of: seats[seat].tiles) else {
            throw Rejection("not in the hand")
        }
        let tiles = try shares.map { try open($0, of: seat) }
        guard Set(tiles.map(Tile.kind)).count == 1 else { throw Rejection("not four of a kind") }
        if seats[seat].riichi != nil, drawn == nil || !positions.contains(drawn!) {
            throw Rejection("the hand is fixed after riichi")
        }
        open(CallWindow(.ankan, from: seat, position: positions[0], tile: tiles[0], kan: positions))
    }

    mutating func kakan(_ seat: Int, _ share: KeyShare) throws {
        guard step == .turn, turn == seat, canKan else { throw Rejection("no kan now") }
        guard seats[seat].tiles.contains(share.position) else { throw Rejection("not in the hand") }
        let tile = try open(share, of: seat)
        guard seats[seat].melds.contains(where: { $0.kind == .pon && $0.lowest == Tile.kind(tile) }) else {
            throw Rejection("no pon to add to")
        }
        open(CallWindow(.kakan, from: seat, position: share.position, tile: tile, kan: [share.position]))
    }

    /// Nobody has won on the tile of a kan, so it is made.
    mutating func completeKan(_ window: CallWindow) {
        let seat = window.from
        let tiles = faces(at: window.kan)
        seats[seat].tiles.removeAll { window.kan.contains($0) }
        if window.source == .ankan {
            seats[seat].melds.append(DeclaredMeld(kind: .ankan, positions: window.kan, tiles: tiles))
            flipDora()
        } else {
            let i = seats[seat].melds.firstIndex { $0.kind == .pon && $0.lowest == Tile.kind(window.tile) }!
            seats[seat].melds[i].kind = .kakan
            seats[seat].melds[i].positions += window.kan
            seats[seat].melds[i].tiles += tiles
            seats[seat].melds[i].addedTile = window.tile
            doraPending += 1
        }
        breakIppatsu()
        drew(Wall.kanDraws + kanCount - 1, seat, afterKan: true)
    }

    mutating func meld(_ seat: Int, _ shares: [KeyShare]) throws {
        guard step == .meld, let pending = pendingMeld, pending.seat == seat else { throw Rejection("no call") }
        let window = pending.window
        let positions = shares.map(\.position)
        let needed = pending.kind == .daiminkan ? 3 : 2
        guard positions.count == needed, Set(positions).count == needed, Set(positions).isSubset(of: seats[seat].tiles) else {
            throw Rejection("not in the hand")
        }
        let tiles = try shares.map { try open($0, of: seat) }
        let called = Tile.kind(window.tile)
        let kinds = (tiles.map(Tile.kind) + [called]).sorted()
        if pending.kind == .chi {
            guard !Kind.isHonor(kinds[0]), kinds[0] % 9 <= 6, kinds == [kinds[0], kinds[0] + 1, kinds[0] + 2] else {
                throw Rejection("not a run")
            }
        } else {
            guard Set(kinds).count == 1 else { throw Rejection("not the same kind") }
        }

        seats[seat].tiles.removeAll { positions.contains($0) }
        seats[seat].melds.append(DeclaredMeld(
            kind: pending.kind, positions: positions + [window.position], tiles: tiles + [window.tile],
            calledTile: window.tile, from: window.from))
        seats[window.from].discards[seats[window.from].discards.count - 1].calledBy = seat
        breakIppatsu()
        pendingMeld = nil

        // whoever completes the third dragon or the fourth wind has to pay for the yakuman
        let triplets = seats[seat].melds.filter { $0.kind != .chi }.map(\.lowest)
        if Kind.isDragon(called) && triplets.count(where: Kind.isDragon) == 3
            || Kind.isWind(called) && triplets.count(where: Kind.isWind) == 4 {
            seats[seat].liable = window.from
        }

        if pending.kind == .daiminkan {
            doraPending += 1
            drew(Wall.kanDraws + kanCount - 1, seat, afterKan: true)
        } else {
            turn = seat
            step = .turn
            drawn = nil
            forbidden = HandState.forbidden(after: pending.kind, of: called, with: tiles.map(Tile.kind))
        }
    }

    /// The kinds that would only swap a tile of the hand for the called one.
    static func forbidden(after meld: MeldKind, of called: TileKind, with own: [TileKind]) -> [TileKind] {
        guard meld == .chi else { return [called] }
        let lowest = min(called, own.min()!)
        if called == lowest, lowest % 9 <= 5 { return [called, lowest + 3] }
        if called == lowest + 2, lowest % 9 >= 1 { return [called, lowest - 1] }
        return [called]
    }

    private mutating func breakIppatsu() {
        for seat in seats.indices { seats[seat].riichi?.ippatsu = false }
    }
}
