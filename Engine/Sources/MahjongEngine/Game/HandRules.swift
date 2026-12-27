import Foundation
import MentalPokerToolkit

// The steps of a hand that do not depend on the rest of the game.

extension HandState {
    // MARK: The deck

    mutating func setDeck(_ cards: [Packed]) throws {
        guard let n = publicKey?.n, cards.count == Tile.count, cards.allSatisfy({ $0.value > 1 && $0.value < n }) else {
            throw Rejection("bad deck")
        }
        deck = cards
        dealingSeat = (dealingSeat + 1) % 4
    }

    mutating func deal() {
        for i in 0..<4 { seats[(dealer + i) % 4].tiles = Array(i * 13..<(i + 1) * 13) }
        flipDora()
        draw(dealer)
    }

    func isGenuine(_ key: TileKey, at position: Int, of seat: Int) -> Bool {
        fingerprints[seat].indices.contains(position) && key.fingerprint(at: position) == fingerprints[seat][position]
    }

    /// Takes the four layers of encryption off a tile.
    func decrypt(_ position: Int, with keys: [TileKey]) -> TileID? {
        guard let publicKey, let code else { return nil }
        let number = keys.reduce(deck[position].value) {
            DecryptionKey(d: $1.exponent.value, n: publicKey.n).decrypt($0)
        }
        return code.tile(number)
    }

    /// Notes what a tile is, after checking the keys to it.
    mutating func open(_ revealed: RevealedTile) throws -> TileID {
        let position = revealed.position
        guard isDealt, faces.indices.contains(position) else { throw Rejection("no such tile") }
        if let face = faces[position] { return face }
        guard revealed.keys.count == 4,
              revealed.keys.indices.allSatisfy({ isGenuine(revealed.keys[$0], at: position, of: $0) }),
              let tile = decrypt(position, with: revealed.keys) else { throw Rejection("wrong keys") }
        faces[position] = tile
        return tile
    }

    /// The same for several tiles, which have to be exactly those at the expected positions.
    mutating func open(_ revealed: [RevealedTile], expected: [Int]) throws -> [TileID] {
        guard revealed.map(\.position).sorted() == expected.sorted() else { throw Rejection("not the right tiles") }
        return try revealed.map { try open($0) }
    }

    /// Notes keys to tiles that everybody may see.
    mutating func reveal(_ shares: [KeyShare], from seat: Int) throws {
        var isNew = false
        for share in shares where revealing[share.position]?[seat] == .some(nil) {
            guard isGenuine(share.key, at: share.position, of: seat) else { throw Rejection("wrong key") }
            isNew = true
            revealing[share.position]![seat] = share.key
            let keys = revealing[share.position]!.compactMap { $0 }
            guard keys.count == 4 else { continue }
            guard let tile = decrypt(share.position, with: keys) else { throw Rejection("not a tile") }
            faces[share.position] = tile
            revealing[share.position] = nil
        }
        guard isNew else { throw Rejection("nothing to reveal") }
    }

    /// Opens the whole deck after the hand. Returns whether it holds every tile once.
    mutating func openAll() -> Bool {
        let hand = self
        let closed = faces.indices.filter { faces[$0] == nil }
        let tiles = concurrentMap(closed) { position in
            hand.decrypt(position, with: hand.seats.map { $0.auditKeys![position] })
        }
        for (position, tile) in zip(closed, tiles) { faces[position] = tile }
        revealing = [:]
        return Set(faces.compactMap { $0 }).count == Tile.count
    }

    // MARK: Drawing

    mutating func flipDora() {
        let position = Wall.doraIndicators + doraCount
        doraCount += 1
        if faces[position] == nil { revealing[position] = [nil, nil, nil, nil] }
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
        step = .audit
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

    mutating func ankan(_ seat: Int, _ revealed: [RevealedTile]) throws {
        guard step == .turn, turn == seat, canKan else { throw Rejection("no kan now") }
        let positions = revealed.map(\.position)
        guard Set(positions).count == 4, positions.count == 4, Set(positions).isSubset(of: seats[seat].tiles) else {
            throw Rejection("not in the hand")
        }
        let tiles = try revealed.map { try open($0) }
        guard Set(tiles.map(Tile.kind)).count == 1 else { throw Rejection("not four of a kind") }
        if seats[seat].riichi != nil, drawn == nil || !positions.contains(drawn!) {
            throw Rejection("the hand is fixed after riichi")
        }
        open(CallWindow(.ankan, from: seat, position: positions[0], tile: tiles[0], kan: positions))
    }

    mutating func kakan(_ seat: Int, _ revealed: RevealedTile) throws {
        guard step == .turn, turn == seat, canKan else { throw Rejection("no kan now") }
        guard seats[seat].tiles.contains(revealed.position) else { throw Rejection("not in the hand") }
        let tile = try open(revealed)
        guard seats[seat].melds.contains(where: { $0.kind == .pon && $0.lowest == Tile.kind(tile) }) else {
            throw Rejection("no pon to add to")
        }
        open(CallWindow(.kakan, from: seat, position: revealed.position, tile: tile, kan: [revealed.position]))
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

    mutating func meld(_ seat: Int, _ revealed: [RevealedTile]) throws {
        guard step == .meld, let pending = pendingMeld, pending.seat == seat else { throw Rejection("no call") }
        let window = pending.window
        let positions = revealed.map(\.position)
        let needed = pending.kind == .daiminkan ? 3 : 2
        guard positions.count == needed, Set(positions).count == needed, Set(positions).isSubset(of: seats[seat].tiles) else {
            throw Rejection("not in the hand")
        }
        let tiles = try revealed.map { try open($0) }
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
