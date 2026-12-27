import Foundation
import MentalPokerToolkit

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
        /// The keys that the seats have given to the tiles, by position and seat.
        var received: [Int: [Int: TileKey]] = [:]
        /// The tiles that only the player knows.
        var faces: [Int: TileID] = [:]
        /// The tiles that the seat has given its key to.
        var given: Set<Int> = []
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
        bus.send(.event(event), to: nil)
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

    // MARK: Messages

    private func receive(_ message: GameMessage, from sender: String) {
        switch message {
        case .event(let event):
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
        case .keys(let number, let from, let to, let shares):
            guard let hand = state.hand, hand.number == number, GameState.seats.contains(from),
                  state.players[from].controller == sender, state.seats(playedBy: peer).contains(to) else { return }
            for share in shares where hand.isGenuine(share.key, at: share.position, of: from) {
                hands[to, default: OwnHand()].received[share.position, default: [:]][from] = share.key
            }
        }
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
            act(for: seat)
        }
    }

    private func giveKeys(of seat: Int) {
        guard let hand = state.hand, hand.isDealt, let keys = keys[seat] else { return }
        for other in GameState.seats {
            let new = hand.seats[other].tiles.filter { hands[seat, default: OwnHand()].given.insert($0).inserted }
            guard !new.isEmpty else { continue }
            if state.players[other].controller == peer {
                for position in new {
                    hands[other, default: OwnHand()].received[position, default: [:]][seat] = keys.key(at: position)
                }
            } else {
                bus.send(
                    .keys(hand: hand.number, from: seat, to: other, new.map(keys.share)), to: state.players[other].controller)
            }
        }
        let shares = hand.revealing.filter { $0.value[seat] == nil && hands[seat]!.given.insert($0.key).inserted }
        if !shares.isEmpty { post(.hand(hand.number, seat: seat, .reveal(shares.keys.sorted().map(keys.share)))) }
    }

    private func openTiles(of seat: Int) {
        guard let hand = state.hand else { return }
        for position in hand.seats[seat].tiles where face(position, seenBy: seat) == nil {
            if let keys = hands[seat]?.received[position], keys.count == 4 {
                hands[seat]!.faces[position] = hand.decrypt(position, with: GameState.seats.map { keys[$0]! })
            }
        }
    }

    /// Shows tiles of a hand to everybody.
    private func reveal(_ positions: [Int], of seat: Int) -> [RevealedTile] {
        positions.map { position in
            let keys = hands[seat]?.received[position] ?? [:]
            return RevealedTile(position: position, keys: GameState.seats.compactMap { keys[$0] })
        }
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
        case .primes:
            guard seat == 0 else { return }
            start(seat, hand) { await Task.detached { .primes(.generate(bits: game.primeBits)) }.value }

        case .shuffle:
            guard seat == hand.dealingSeat, let publicKey = hand.publicKey else { return }
            // whoever shuffles after the first player keeps the order of a fixed wall
            let order = riggedWalls[hand.number].map { seat == 0 ? $0 : Array($0.indices) }
            start(seat, hand) { [weak self] in
                let (keys, deck) = try await Task.detached {
                    let keys = try SeatKeys.generate(for: publicKey)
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
            guard own.auditKeys == nil, let keys = keys[seat] else { return }
            start(seat, hand) { .audit(keys.allKeys) }

        case .result:
            guard !own.isReady, game.players[seat].kind != .human else { return }
            start(seat, hand) { [pace] in
                await think(pace())
                return .ready
            }
        }
    }
}
