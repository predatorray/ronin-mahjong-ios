import Foundation

extension Session {
    /// What this device shows. It never holds anything that the player should not know.
    var snapshot: Snapshot {
        let table = game.map { TableBuilder(session: self, game: $0).table }
        let players = lobby.seats.map { $0.map(playerState) }
        return Snapshot(
            screen: table != nil ? .table : isInLobby ? .lobby : .connecting,
            mode: room == nil ? .local : .online,
            room: room?.code,
            isHost: isHost,
            connected: 1 + (room?.members.count ?? 0),
            linked: isLinked,
            problem: room?.problem,
            rules: game?.state.rules ?? lobby.rules,
            lobby: table == nil ? LobbyState(seats: players, canStart: canStart) : nil,
            table: table,
            calls: calls.map { CallState(id: $0.id, seat: ($0.seat - (mySeat ?? 0) + 4) % 4, line: $0.line) })
    }

    private var isInLobby: Bool { room == nil || room!.state != nil && room!.problem != .full }

    /// Whether those are connected whom this device needs: the host, or for the host anybody.
    private var isLinked: Bool {
        guard let room, let game else { return true }
        if !isHost { return room.isHere(game.state.host) }
        let others = game.state.players.map(\.controller).filter { $0 != me }
        return others.isEmpty || others.contains(where: room.isHere)
    }

    fileprivate func playerState(_ player: Player) -> PlayerState {
        PlayerState(
            name: player.name, avatar: player.avatar, kind: player.kind,
            botLevel: player.kind == .bot ? player.botLevel ?? .normal : nil,
            isMe: player.kind == .human && player.controller == me)
    }
}

@EngineActor
private struct TableBuilder {
    let session: Session
    let game: Game
    let state: GameState
    let hand: HandState
    let mySeat: Int?
    /// My tiles, if I have a seat and know them.
    let held: [HeldTile]?
    /// How many tiles of each kind I can see.
    let visible: [Int]
    /// The hand is over, so everybody may see all tiles.
    let isOver: Bool

    init(session: Session, game: Game) {
        self.session = session
        self.game = game
        state = game.state
        hand = state.hand!
        mySeat = session.mySeat
        isOver = hand.step == .result
        held = mySeat.flatMap(game.heldTiles)
        visible = hand.visibleTiles(with: held ?? [])
    }

    /// Where a seat is on this device's screen.
    private func place(_ seat: Int) -> Int { (seat - (mySeat ?? 0) + 4) % 4 }

    /// Sorts what is listed by seat.
    private func byPlace<Value>(_ values: [Value]) -> [Value] {
        (0..<4).map { values[($0 + (mySeat ?? 0)) % 4] }
    }

    var table: TableState {
        let concealed = held?.map(\.tile) ?? []
        // before a draw
        let isResting = concealed.count % 3 == 1 && !isOver
        let shuffled: Int? = switch hand.step {
        case .shuffle, .lock: hand.dealingSeat
        default: nil
        }
        var waits: [Wait] = []
        var isFuriten = false
        if let mySeat, isResting {
            waits = self.waits(concealed)
            isFuriten = hand.isFuriten(mySeat, concealed)
        }
        return TableState(
            hand: hand.number,
            step: hand.step,
            shuffled: shuffled,
            roundWind: state.roundWind,
            kyoku: state.kyoku,
            honba: state.honba,
            riichiSticks: state.riichiSticks,
            tilesLeft: hand.isDealt ? hand.tilesLeft : nil,
            doraIndicators: hand.doraIndicators,
            doraKinds: Set(hand.dora).sorted(),
            seats: byPlace(GameState.seats.map(seat)),
            spectating: mySeat == nil,
            waits: waits,
            furiten: isFuriten,
            prompt: session.human?.question.map(prompt),
            result: hand.outcome.map(result),
            final: state.final?.map { Standing(seat: place($0.seat), rank: $0.rank, score: $0.score, points: $0.points) },
            handsPlayed: state.handsPlayed)
    }

    private func seat(_ seat: Int) -> SeatState {
        let own = hand.seats[seat]
        let player = state.players[seat]
        func tile(_ position: Int) -> SeatState.HeldTile {
            .init(i: position, t: seat == mySeat ? game.face(position, seenBy: seat) : isOver ? hand.faces[position] : nil)
        }
        let drawn = hand.step == .turn && hand.turn == seat ? hand.drawn : nil
        return SeatState(
            seat: seat,
            player: session.playerState(player),
            wind: (seat - hand.dealer + 4) % 4,
            score: state.scores[seat],
            // never the seats that still have to answer a call: that would tell what they hold
            active: hand.step == .turn && hand.turn == seat || hand.step == .calls && hand.window?.from == seat,
            riichi: own.hasRiichi,
            disconnected: player.kind == .human && session.room?.isHere(player.controller) == false,
            hand: own.tiles.filter { $0 != drawn }.map(tile).sorted { ($0.t ?? -1, $0.i) < ($1.t ?? -1, $1.i) },
            drawn: drawn.map(tile),
            melds: own.melds.map { Meld($0, of: seat) },
            discards: own.discards.map {
                .init(i: $0.position, t: $0.tile, riichi: $0.isRiichi, called: $0.calledBy != nil, drawn: $0.wasDrawn)
            })
    }

    private func waits(_ concealed: [TileID]) -> [Wait] {
        hand.waits(of: concealed, mySeat!).map { Wait(kind: $0, left: 4 - visible[$0]) }
    }

    private func prompt(_ question: HumanPlayer.Question) -> Prompt {
        func tiles(_ held: [HeldTile], _ positions: [Int]) -> [TileID] {
            positions.map { position in held.first { $0.position == position }!.tile }
        }
        switch question.choice {
        case .turn(let options):
            var prompt = Prompt(
                id: question.id, kind: .turn, deadline: question.deadline, total: Double(state.rules.turnSeconds))
            prompt.discards = options.discards
            prompt.riichi = options.riichi
            var byKind: [TileKind: [Wait]] = [:]
            for held in options.hand where options.discards.contains(held.position) {
                let kind = Tile.kind(held.tile)
                let waits = byKind[kind] ?? waits(options.hand.filter { $0 != held }.map(\.tile))
                byKind[kind] = waits
                if !waits.isEmpty { prompt.waitsAfter[held.position] = waits }
            }
            prompt.tsumo = options.tsumo
            prompt.kyuushu = options.kyuushu
            prompt.options = options.ankan.map { .init(action: .ankan, indices: $0, tiles: tiles(options.hand, $0)) }
                + options.kakan.map { .init(action: .kakan, indices: [$0], tiles: tiles(options.hand, [$0])) }
            return prompt

        case .call(let options):
            var prompt = Prompt(
                id: question.id, kind: .call, deadline: question.deadline, total: Double(state.rules.callSeconds))
            prompt.tile = options.tile
            prompt.ron = options.ron
            for (action, choices) in [(Prompt.Action.pon, options.pon), (.kan, options.kan), (.chi, options.chi)] {
                prompt.options += choices.map { .init(action: action, indices: $0, tiles: tiles(options.hand, $0)) }
            }
            return prompt
        }
    }

    private func result(_ outcome: HandOutcome) -> HandResult {
        HandResult(
            roundWind: outcome.roundWind,
            kyoku: outcome.kyoku,
            honba: outcome.honba,
            draw: outcome.draw,
            wins: outcome.wins.map { win in
                HandResult.Win(
                    seat: place(win.seat), from: win.from.map(place), hand: win.hand.filter { $0 != win.winningTile }.sorted(),
                    winTile: win.winningTile, melds: hand.seats[win.seat].melds.map { Meld($0, of: win.seat) },
                    score: win.score, points: win.points, pao: win.liable.map(place))
            },
            tenpai: outcome.tenpai.map { seat in
                HandResult.Tenpai(
                    seat: place(seat), hand: hand.faces(at: hand.seats[seat].tiles).sorted(),
                    melds: hand.seats[seat].melds.map { Meld($0, of: seat) })
            },
            nagashi: outcome.nagashi.map(place),
            culprit: outcome.culprit.map(place),
            deltas: byPlace(outcome.deltas),
            scoresAfter: byPlace(outcome.scores),
            doraIndicators: hand.doraIndicators,
            uraIndicators: outcome.uraIndicators,
            waitingForMe: state.phase == .playing && mySeat.map { !hand.seats[$0].isReady } ?? false)
    }
}

extension HandResult.Win {
    init(
        seat: Int, from: Int?, hand: [TileID], winTile: TileID, melds: [Meld], score: Score, points: Int, pao: Int? = nil
    ) {
        self.init(
            seat: seat, from: from, hand: hand, winTile: winTile, melds: melds, han: score.han, fu: score.fu,
            yakuman: score.yakuman, limit: score.limit, points: points, pao: pao,
            yaku: score.entries.map { .init(yaku: $0.yaku, han: $0.han, yakuman: $0.yakuman) },
            dora: score.dora, aka: score.redFives, ura: score.uraDora)
    }
}

extension Meld {
    /// - Parameter seat: who declared it.
    init(_ meld: DeclaredMeld, of seat: Int) {
        type = meld.kind
        tiles = zip(meld.positions, meld.tiles).map { LaidTile(i: $0, t: $1) }
        guard let calledTile = meld.calledTile, let from = meld.from else {
            tiles[0].faceDown = true
            tiles[3].faceDown = true
            return
        }
        // the called tile lies sideways and points at the player it came from
        var called = [take(calledTile)]
        if let addedTile = meld.addedTile {
            called.append(take(addedTile))
            called[1].stacked = true
        }
        let place = switch (from - seat + 4) % 4 {
        case 3: 0
        case 2: 1
        default: tiles.count
        }
        tiles.insert(contentsOf: called, at: place)
    }

    private mutating func take(_ tile: TileID) -> LaidTile {
        var laid = tiles.remove(at: tiles.firstIndex { $0.t == tile }!)
        laid.sideways = true
        return laid
    }
}
