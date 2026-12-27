import Foundation

/// Why an event was ignored: it came too late, or somebody tries to cheat.
struct Rejection: Error, Equatable {
    var reason: String

    init(_ reason: String) {
        self.reason = reason
    }
}

private func require(_ condition: Bool, _ reason: @autoclosure () -> String) throws {
    guard condition else { throw Rejection(reason()) }
}

extension GameState {
    /// Applies an event, or throws ``Rejection`` and stays as it is.
    /// - Parameter sender: the peer that the event really came from.
    mutating func apply(_ event: GameEvent, from sender: String) throws {
        var next = self
        try next.handle(event, from: sender)
        self = next
    }

    private mutating func handle(_ event: GameEvent, from sender: String) throws {
        switch event {
        case .start(let players, let rules):
            try require(sender == host, "only the host starts the game")
            try require(phase == .waiting, "already started")
            try require(players.count == 4, "need four players")
            try require(rules.isValid, "bad rules")
            self.players = players
            self.rules = rules
            scores = [Int](repeating: rules.startingPoints, count: 4)
            phase = .playing
            startHand()

        case .replace(let seat, let player):
            try require(sender == host, "only the host replaces players")
            try require(phase == .playing && GameState.seats.contains(seat), "nobody to replace")
            players[seat] = player
            guard hand!.step != .result else { return }
            if hand!.step == .audit {
                // Leaving now does not save anybody from the result. But a win does not count without
                // the proof that it was fair.
                hand!.dropWins(of: seat, instead: .replaced)
            } else {
                hand!.end(.draw(.replaced))
            }
            finishHand(audited: false)

        case .hand(let number, let seat, let event):
            try require(phase == .playing && number == hand?.number, "not in this hand")
            try require(GameState.seats.contains(seat) && players[seat].controller == sender, "not the player's seat")
            try handle(event, seat)
        }
    }

    mutating func startHand() {
        hand = HandState(number: (hand?.number ?? 0) + 1, dealer: (kyoku - 1) % 4)
    }

    private mutating func finishHand(audited: Bool) {
        settle(audited: audited)
        hand!.step = .result
    }

    private mutating func handle(_ event: HandEvent, _ seat: Int) throws {
        var h = hand!
        switch event {
        case .shuffled(let deck):
            try require(h.step == .shuffle && seat == h.dealingSeat, "unexpected shuffle")
            try h.pass(on: deck)
            h.step = h.decks.count == 4 ? .lock : .shuffle

        case .locked(let deck, let fingerprints):
            try require(h.step == .lock && seat == h.dealingSeat, "unexpected lock")
            try require(fingerprints.count == Tile.count, "bad fingerprints")
            try h.pass(on: deck)
            h.fingerprints[seat] = fingerprints
            if h.decks.count == 8 { h.deal() } else { h.step = .lock }

        case .keys(let shares):
            try h.give(shares, from: seat)

        case .discard(let tile, let riichi):
            try discard(&h, seat, tile, riichi: riichi)

        case .tsumo(let tiles):
            try require(h.step == .turn && h.turn == seat, "not the player's turn")
            guard let drawn = h.drawn else { throw Rejection("nothing drawn") }
            let concealed = try h.open(tiles, of: seat, expected: h.seats[seat].tiles)
            let win = WinRecord(
                seat: seat, from: nil, tiles: h.seats[seat].tiles, winningTile: h.faces[drawn]!,
                flags: h.winFlags(seat, isTsumo: true))
            try require(winningHand(win, concealed, in: h).score() != nil, "no yaku")
            h.end(.wins([win]))

        case .kyuushu(let tiles):
            try require(h.step == .turn && h.turn == seat, "not the player's turn")
            try require(rules.abortiveDraws && h.isFirstTurn(of: seat) && h.drawn != nil, "too late to abort")
            let kinds = Set(try h.open(tiles, of: seat, expected: h.seats[seat].tiles).map(Tile.kind))
            try require(kinds.count(where: Kind.isTerminalOrHonor) >= 9, "not nine terminals")
            h.end(.draw(.kyuushu))

        case .ankan(let tiles):
            try h.ankan(seat, tiles)

        case .kakan(let tile):
            try h.kakan(seat, tile)

        case .answer(let answer, let tiles):
            try self.answer(&h, seat, answer, tiles)

        case .meld(let tiles):
            try h.meld(seat, tiles)

        case .cancelMeld:
            guard h.step == .meld, let pending = h.pendingMeld, pending.seat == seat else {
                throw Rejection("no call to cancel")
            }
            h.pendingMeld = nil
            h.window = pending.window
            h.window!.answers[seat] = .pass
            h.step = .calls
            closeWindow(&h)

        case .tenpai(let tiles):
            try require(h.step == .tenpai && h.seats[seat].isTenpai == nil, "unexpected tenpai")
            var isTenpai = false
            if let tiles {
                let concealed = try h.open(tiles, of: seat, expected: h.seats[seat].tiles)
                isTenpai = !h.waits(of: concealed, seat).isEmpty
            }
            h.seats[seat].isTenpai = isTenpai
            if h.seats.allSatisfy({ $0.isTenpai != nil }) { h.end(.draw(.exhaustive)) }

        case .spoiled(let tiles):
            try h.complain(about: tiles, seat)

        case .audit(let seed):
            try require(h.step == .audit && h.seats[seat].keys == nil, "unexpected audit")
            try require(seed.count == SeatKeys.seedSize, "not a seed")
            h.seats[seat].keys = SeatKeys(seed: seed)
            let keys = h.seats.compactMap(\.keys)
            if keys.count == 4 {
                let (culprit, faces) = h.audit(keys)
                h.revealing = []
                if let culprit {
                    h.culprit = culprit
                    h.dropWins(of: culprit, instead: .tampered)
                } else {
                    h.faces = faces
                }
                hand = h
                finishHand(audited: culprit == nil)
                return
            }

        case .ready:
            try require(h.step == .result, "no result yet")
            h.seats[seat].isReady = true
            if h.seats.allSatisfy(\.isReady) {
                hand = h
                advance()
                return
            }
        }
        if h.isPlaying, h.hasDoubles { h.end(.draw(.tampered)) }
        hand = h
    }

    // MARK: Discards and calls

    private func discard(_ h: inout HandState, _ seat: Int, _ share: KeyShare, riichi: Bool) throws {
        try require(h.step == .turn && h.turn == seat, "not the player's turn")
        let position = share.position
        try require(h.seats[seat].tiles.contains(position), "not in the hand")
        let tile = try h.open(share, of: seat)
        try require(!h.forbidden.contains(Tile.kind(tile)), "may not be discarded after this call")
        if h.seats[seat].riichi != nil {
            try require(!riichi && position == h.drawn, "the hand is fixed after riichi")
            h.seats[seat].riichi!.ippatsu = false
        } else if riichi {
            try require(h.seats[seat].melds.areClosed, "the hand is open")
            try require(scores[seat] >= 1000 && h.tilesLeft >= 4, "too late for riichi")
            h.seats[seat].riichi = .init(discard: h.seats[seat].discards.count, isDouble: h.isFirstTurn(of: seat))
        }
        h.seats[seat].tiles.removeAll { $0 == position }
        h.seats[seat].discards.append(.init(position: position, tile: tile, wasDrawn: position == h.drawn, isRiichi: riichi))
        h.seats[seat].passed = []
        h.drawn = nil
        h.drewAfterKan = false
        h.forbidden = []
        while h.doraPending > 0 {
            h.flipDora()
            h.doraPending -= 1
        }
        h.open(CallWindow(.discard, from: seat, position: position, tile: tile, isLast: h.tilesLeft == 0))
    }

    private mutating func answer(_ h: inout HandState, _ seat: Int, _ answer: CallAnswer, _ tiles: [KeyShare]?) throws {
        guard h.step == .calls, let window = h.window, window.answers[seat] == nil else {
            throw Rejection("nothing to answer")
        }
        var answer = answer
        switch answer {
        case .pass: break
        case .ron:
            guard let tiles, let concealed = try? h.open(tiles, of: seat, expected: h.seats[seat].tiles),
                  canRon(h, seat, concealed) else { answer = .pass; break }
        case .pon, .chi, .kan:
            if window.source != .discard || window.isLast || h.seats[seat].riichi != nil
                || answer == .chi && seat != (window.from + 1) % 4
                || answer == .kan && !h.canKan { answer = .pass }
        }
        if answer != .ron {
            let kind = Tile.kind(window.tile)
            h.seats[seat].passed.insert(kind)
            if h.seats[seat].riichi != nil { h.seats[seat].passedInRiichi.insert(kind) }
        }
        h.window!.answers[seat] = answer
        if h.window!.answers.allSatisfy({ $0 != nil }) { closeWindow(&h) }
    }

    /// Goes on after everybody has answered.
    private mutating func closeWindow(_ h: inout HandState) {
        let window = h.window!
        h.window = nil
        // the next player has precedence
        let others = (1...3).map { (window.from + $0) % 4 }

        let rons = others.filter { window.answers[$0] == .ron }
        if !rons.isEmpty {
            if rons.count == 3, rules.tripleRonAbort { return h.end(.draw(.sanchahou)) }
            return h.end(.wins((rules.doubleRon ? rons : [rons[0]]).map { h.ron($0, window) }))
        }

        if window.source != .discard { return h.completeKan(window) }

        // nobody has won on the discard, so a riichi declared with it is valid
        if h.seats[window.from].riichi?.isAccepted == false {
            h.seats[window.from].riichi!.isAccepted = true
            scores[window.from] -= 1000
            riichiSticks += 1
        }
        if rules.abortiveDraws, let reason = h.abortion { return h.end(.draw(reason)) }

        let claim = others.first { window.answers[$0] == .pon || window.answers[$0] == .kan }
            ?? others.first { window.answers[$0] == .chi }
        if let claim {
            let kind: MeldKind = switch window.answers[claim] {
            case .kan: .daiminkan
            case .pon: .pon
            default: .chi
            }
            h.pendingMeld = PendingMeld(seat: claim, kind: kind, window: window)
            h.step = .meld
        } else if h.tilesLeft <= 0 {
            h.step = .tenpai
        } else {
            h.draw(others[0])
        }
    }
}
