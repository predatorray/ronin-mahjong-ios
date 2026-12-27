import Foundation

/// The part of this device in a game: follows the events, and does what has to be done for the seats
/// that it plays. That is not only to decide. A seat also shuffles, gives the others the keys to their
/// tiles, and publishes its keys at the end.
@EngineActor
final class Game {
    private(set) var state: GameState
    /// The keys of our seats for the current hand.
    private(set) var keys: [Int: SeatKeys]
    let peer: String

    /// Called with every event that the state has accepted.
    var applied: (GameEvent) -> Void = { _ in }
    var changed: () -> Void = {}
    /// Fixed walls by the number of the hand, for tests: the tile at each position.
    var riggedWalls: [Int: [TileID]] = [:]
    /// Events that came too late, or that somebody tried to cheat with.
    private(set) var rejections: [Rejection] = []

    private let bus: any GameBus
    /// The time that bots take on average.
    private let pace: () -> Duration
    private let makeDecider: (Player) -> any Decider
    private var deciders: [Int: (player: Player, decider: any Decider)] = [:]
    private var hands: [Int: OwnHand] = [:]
    private var jobs: [Job: Task<Void, Never>] = [:]
    /// The jobs that are done. What they have led to can still be on its way to the others.
    private var done: Set<Job> = []

    /// What this device knows about one of its seats in the current hand.
    private struct OwnHand {
        /// The tiles that only the player knows.
        var faces: [Int: TileID] = [:]
        /// The tiles that the seat has given its key to.
        var given: Set<Int> = []
        /// Cards that are no tile, or the same one as another.
        var spoiled: Set<Int> = []
        var hasComplained = false
        /// The tiles for the call that the player has made.
        var plannedMeld: [Int] = []
    }

    /// A seat has at most one thing to do in each step.
    private struct Job: Hashable {
        var hand: Int
        var moment: Int
        var seat: Int
    }

    init(
        state: GameState, keys: [Int: SeatKeys] = [:], peer: String, bus: any GameBus, pace: @escaping () -> Duration,
        makeDecider: @escaping (Player) -> any Decider
    ) {
        self.state = state
        self.keys = keys
        self.peer = peer
        self.bus = bus
        self.pace = pace
        self.makeDecider = makeDecider
        bus.receive = { [weak self] in self?.receive($0, from: $1) }
    }

    /// Goes on with a game that was stored.
    func resume() {
        updateDeciders()
        work()
    }

    func close() {
        for job in jobs.values { job.cancel() }
        jobs = [:]
        bus.close()
    }

    func post(_ event: GameEvent) {
        bus.send(event)
    }

    func decider(of seat: Int) -> (any Decider)? { deciders[seat]?.decider }

    /// The player has seen the result.
    func ready(_ seat: Int) {
        guard let hand = state.hand, hand.step == .result, !hand.seats[seat].isReady else { return }
        post(.hand(hand.number, seat: seat, .ready))
    }

    /// The tile at a position, if it is public or in the hand of the seat, which has to be ours.
    func face(_ position: Int, seenBy seat: Int?) -> TileID? {
        state.hand?.faces[position] ?? seat.flatMap { hands[$0]?.faces[position] }
    }

    /// nil while keys are missing.
    func heldTiles(_ seat: Int) -> [HeldTile]? {
        let positions = state.hand!.seats[seat].tiles
        let held = positions.compactMap { position in
            face(position, seenBy: seat).map { HeldTile(position: position, tile: $0) }
        }
        return held.count == positions.count ? held : nil
    }

    // MARK: Events

    private func receive(_ event: GameEvent, from sender: String) {
        let hand = state.hand?.number
        do {
            try state.apply(event, from: sender)
        } catch {
            if let rejection = error as? Rejection { rejections.append(rejection) }
            return
        }
        if state.hand?.number != hand {
            keys = [:]
            hands = [:]
        }
        cancelOutdatedJobs()
        updateDeciders()
        applied(event)
        work()
        changed()
    }

    private func updateDeciders() {
        for (seat, player) in state.players.enumerated() {
            if player.controller != peer {
                deciders[seat] = nil
            } else if deciders[seat]?.player != player {
                deciders[seat] = (player, makeDecider(player))
            }
        }
    }

    private func cancelOutdatedJobs() {
        for (job, task) in jobs where job.hand != state.hand?.number || job.moment != state.hand?.moment {
            task.cancel()
            jobs[job] = nil
            done.remove(job)
        }
    }

    private func job(of seat: Int, _ hand: HandState) -> Job { Job(hand: hand.number, moment: hand.moment, seat: seat) }

    // MARK: Work

    private func work() {
        guard state.phase == .playing else { return }
        let seats = state.seats(playedBy: peer)
        for seat in seats { giveKeys(of: seat) }
        for seat in seats {
            openTiles(of: seat)
            if complain(for: seat) { continue }
            act(for: seat)
        }
    }

    private func giveKeys(of seat: Int) {
        guard let hand = state.hand, let keys = keys[seat] else { return }
        let new = hand.owedKeys(of: seat).filter { hands[seat, default: OwnHand()].given.insert($0).inserted }
        if !new.isEmpty { post(.hand(hand.number, seat: seat, .keys(new.map(keys.share)))) }
    }

    private func openTiles(of seat: Int) {
        guard let hand = state.hand, hand.isPlaying, let keys = keys[seat] else { return }
        var own = hands[seat] ?? OwnHand()
        let new = hand.seats[seat].tiles.filter {
            hand.faces[$0] == nil && own.faces[$0] == nil && hand.isReadable($0, by: seat)
        }
        let tiles = concurrentMap(new) { hand.decrypt($0, with: keys.share($0).key) }
        for (position, tile) in zip(new, tiles) {
            if let tile { own.faces[position] = tile } else { own.spoiled.insert(position) }
        }
        // the same tile twice, one of them in this hand
        let places = Dictionary(grouping: own.faces.keys + hand.faces.indices.filter { hand.faces[$0] != nil && own.faces[$0] == nil }) {
            own.faces[$0] ?? hand.faces[$0]!
        }
        for doubled in places.values where doubled.count > 1 { own.spoiled.formUnion(doubled) }
        hands[seat] = own
    }

    /// Shows everybody that the deck was changed, if it was. Returns whether that is so.
    private func complain(for seat: Int) -> Bool {
        guard let hand = state.hand, hand.isPlaying, let own = hands[seat], !own.spoiled.isEmpty else { return false }
        let spoiled = hand.seats[seat].tiles.filter(own.spoiled.contains)
        guard !own.hasComplained, !spoiled.isEmpty else { return own.hasComplained }
        hands[seat]!.hasComplained = true
        post(.hand(hand.number, seat: seat, .spoiled(reveal(spoiled, of: seat))))
        return true
    }

    /// Shows tiles of a hand to everybody.
    private func reveal(_ positions: [Int], of seat: Int) -> [KeyShare] {
        positions.compactMap { keys[seat]?.share($0) }
    }

    /// Does something for a seat, once in each step.
    private func start(_ seat: Int, _ hand: HandState, _ work: @escaping @EngineActor () async throws -> HandEvent) {
        let job = job(of: seat, hand)
        guard jobs[job] == nil else { return }
        jobs[job] = Task { [weak self] in
            guard let event = try? await work(), !Task.isCancelled else { return }
            self?.done.insert(job)
            self?.post(.hand(hand.number, seat: seat, event))
        }
    }

    private func act(for seat: Int) {
        guard let hand = state.hand else { return }
        let game = state
        let own = hand.seats[seat]
        switch hand.step {
        case .shuffle:
            guard seat == hand.dealingSeat else { return }
            // whoever shuffles after the first player keeps the order of a fixed wall
            let order = riggedWalls[hand.number].map { seat == 0 ? $0 : Array($0.indices) }
            start(seat, hand) { [weak self] in
                let (keys, deck) = await Task.detached {
                    let keys = SeatKeys()
                    return (keys, keys.shuffle(hand.deck, order: order))
                }.value
                try Task.checkCancellation()
                self?.keys[seat] = keys
                return .shuffled(deck)
            }

        case .lock:
            guard seat == hand.dealingSeat, let keys = keys[seat] else { return }
            start(seat, hand) {
                await Task.detached { .locked(keys.lock(hand.deck), fingerprints: keys.fingerprints) }.value
            }

        case .turn:
            guard hand.turn == seat, let held = heldTiles(seat), let options = game.turnOptions(seat, held),
                  let decider = decider(of: seat) else { return }
            start(seat, hand) { [self] in
                switch await decider.decide(options, seat: seat, in: game) {
                case .discard(let position, let riichi): .discard(reveal([position], of: seat)[0], riichi: riichi)
                case .tsumo: .tsumo(reveal(own.tiles, of: seat))
                case .ankan(let positions): .ankan(reveal(positions, of: seat))
                case .kakan(let position): .kakan(reveal([position], of: seat)[0])
                case .kyuushu: .kyuushu(reveal(own.tiles, of: seat))
                }
            }

        case .calls:
            guard let held = heldTiles(seat), let options = game.callOptions(seat, held),
                  let decider = decider(of: seat) else { return }
            decider.update(options)
            let job = job(of: seat, hand)
            if !options.isChoice, !done.contains(job) {
                // somebody else was faster, so do not think any longer
                jobs.removeValue(forKey: job)?.cancel()
            }
            start(seat, hand) { [self] in
                let action = options.isChoice ? await decider.decide(options, seat: seat, in: game) : .pass
                try Task.checkCancellation()
                hands[seat]?.plannedMeld = action.tiles
                return switch action {
                case .pass: .answer(.pass, hand: nil)
                case .ron: .answer(.ron, hand: reveal(own.tiles, of: seat))
                case .pon: .answer(.pon, hand: nil)
                case .chi: .answer(.chi, hand: nil)
                case .kan: .answer(.kan, hand: nil)
                }
            }

        case .meld:
            guard hand.pendingMeld?.seat == seat else { return }
            start(seat, hand) { [self] in
                // after the app was closed in between, the choice is lost
                let tiles = hands[seat]?.plannedMeld ?? []
                return tiles.isEmpty ? .cancelMeld : .meld(reveal(tiles, of: seat))
            }

        case .tenpai:
            guard own.isTenpai == nil, let held = heldTiles(seat) else { return }
            start(seat, hand) { [self] in
                .tenpai(hand.waits(of: held.map(\.tile), seat).isEmpty ? nil : reveal(own.tiles, of: seat))
            }

        case .audit:
            guard own.keys == nil, let keys = keys[seat] else { return }
            start(seat, hand) { .audit(seed: keys.seed) }

        case .result:
            guard !own.isReady, game.players[seat].kind != .human else { return }
            start(seat, hand) { [pace] in
                await think(pace())
                return .ready
            }
        }
    }
}
