// What a player can do. The app, the bots and the agents choose from this; the reducer checks the
// choice again.

struct HeldTile: Equatable, Sendable {
    var position: Int
    var tile: TileID
}

enum TurnAction: Equatable, Sendable {
    case discard(Int, riichi: Bool = false)
    case tsumo
    case ankan([Int])
    case kakan(Int)
    case kyuushu
}

enum CallAction: Equatable, Sendable {
    case pass, ron
    case pon([Int]), chi([Int]), kan([Int])

    /// The tiles of the hand that go into the meld.
    var tiles: [Int] {
        switch self {
        case .pass, .ron: []
        case .pon(let positions), .chi(let positions), .kan(let positions): positions
        }
    }
}

struct TurnOptions: Equatable, Sendable {
    var hand: [HeldTile]
    var drawn: Int?
    var discards: [Int]
    /// The discards that leave the hand ready.
    var riichi: [Int] = []
    var tsumo = false
    var ankan: [[Int]] = []
    var kakan: [Int] = []
    var kyuushu = false

    /// Used when a player takes too long.
    var fallback: TurnAction {
        .discard(discards.first { $0 == drawn } ?? discards.last!)
    }

    func allows(_ action: TurnAction) -> Bool {
        switch action {
        case .discard(let position, let riichi): (riichi ? self.riichi : discards).contains(position)
        case .tsumo: tsumo
        case .ankan(let positions): ankan.contains(positions)
        case .kakan(let position): kakan.contains(position)
        case .kyuushu: kyuushu
        }
    }
}

struct CallOptions: Equatable, Sendable {
    var hand: [HeldTile]
    var tile: TileID
    var from: Int
    var ron = false
    var pon: [[Int]] = []
    var chi: [[Int]] = []
    var kan: [[Int]] = []

    /// Whether there is anything to do but pass.
    var isChoice: Bool { ron || !pon.isEmpty || !chi.isEmpty || !kan.isEmpty }

    func allows(_ action: CallAction) -> Bool {
        switch action {
        case .pass: true
        case .ron: ron
        case .pon(let positions): pon.contains(positions)
        case .chi(let positions): chi.contains(positions)
        case .kan(let positions): kan.contains(positions)
        }
    }
}

extension GameState {
    /// - Parameter hand: the tiles of the player, who is the only one to know them.
    func turnOptions(_ seat: Int, _ held: [HeldTile]) -> TurnOptions? {
        guard phase == .playing, let h = hand, h.step == .turn, h.turn == seat else { return nil }
        let own = h.seats[seat]
        let tiles = held.map(\.tile)
        let kinds = tiles.map(Tile.kind)
        var options = TurnOptions(
            hand: held, drawn: h.drawn,
            discards: own.riichi != nil
                ? [h.drawn].compactMap { $0 }
                : held.filter { !h.forbidden.contains(Tile.kind($0.tile)) }.map(\.position))

        if own.riichi == nil, own.melds.areClosed, scores[seat] >= 1000, h.tilesLeft >= 4 {
            options.riichi = held.filter { tile in
                !h.waits(of: held.filter { $0 != tile }.map(\.tile), seat).isEmpty
            }.map(\.position)
        }
        if let drawn = held.first(where: { $0.position == h.drawn }) {
            let win = WinRecord(
                seat: seat, tiles: own.tiles, winningTile: drawn.tile, flags: h.winFlags(seat, isTsumo: true))
            options.tsumo = winningHand(win, tiles, in: h).score() != nil
            options.kyuushu = rules.abortiveDraws && h.isFirstTurn(of: seat)
                && Set(kinds).count(where: Kind.isTerminalOrHonor) >= 9
        }
        guard h.canKan else { return options }
        var seen: Set<TileKind> = []
        for kind in kinds where seen.insert(kind).inserted {
            let four = held.filter { Tile.kind($0.tile) == kind }
            guard four.count == 4 else { continue }
            if own.riichi != nil {
                // only if it does not change what the hand waits for
                guard four.contains(where: { $0.position == h.drawn }) else { continue }
                let before = h.waits(of: held.filter { $0.position != h.drawn }.map(\.tile), seat)
                let after = Shanten.waits(
                    Tile.counts(tiles.filter { Tile.kind($0) != kind }), melds: own.melds.count + 1)
                guard !before.isEmpty, before == after else { continue }
            }
            options.ankan.append(four.map(\.position))
        }
        if own.riichi == nil {
            options.kakan = own.melds.filter { $0.kind == .pon }.compactMap { pon in
                held.first { Tile.kind($0.tile) == pon.lowest }?.position
            }
        }
        return options
    }

    func callOptions(_ seat: Int, _ held: [HeldTile]) -> CallOptions? {
        guard phase == .playing, let h = hand, h.step == .calls, let window = h.window, window.answers[seat] == nil else {
            return nil
        }
        var options = CallOptions(hand: held, tile: window.tile, from: window.from)
        options.ron = canRon(h, seat, held.map(\.tile))
        guard window.source == .discard, !window.isLast, h.seats[seat].riichi == nil else {
            return options.leavingOutBeaten(by: window, seat, rules)
        }

        let called = Tile.kind(window.tile)
        /// Leaves out calls after which nothing may be discarded, and those that look like another one.
        func offers(_ kind: MeldKind, _ groups: [[HeldTile]]) -> [[Int]] {
            var seen: Set<[TileID]> = []
            return groups.filter { group in
                let forbidden = HandState.forbidden(after: kind, of: called, with: group.map { Tile.kind($0.tile) })
                return seen.insert(group.map { Tile.isRed($0.tile) ? -1 : Tile.kind($0.tile) }.sorted()).inserted
                    && held.contains { !group.contains($0) && !forbidden.contains(Tile.kind($0.tile)) }
            }.map { $0.map(\.position) }
        }
        func tiles(of kind: TileKind) -> [HeldTile] { held.filter { Tile.kind($0.tile) == kind } }

        let same = tiles(of: called)
        options.pon = offers(.pon, same.indices.flatMap { i in same[(i + 1)...].map { [same[i], $0] } })
        if same.count == 3, h.canKan { options.kan = [same.map(\.position)] }
        if seat == (window.from + 1) % 4, !Kind.isHonor(called) {
            for (a, b) in [(-2, -1), (-1, 1), (1, 2)] where (0...8).contains(called % 9 + a) && (0...8).contains(called % 9 + b) {
                options.chi += offers(.chi, tiles(of: called + a).flatMap { x in tiles(of: called + b).map { [x, $0] } })
            }
        }
        return options.leavingOutBeaten(by: window, seat, rules)
    }
}

extension CallOptions {
    /// Leaves out what has already lost to the answer of somebody else, so that nobody has to wait for
    /// it. Ron goes before pon and kan, and these before chi.
    fileprivate func leavingOutBeaten(by window: CallWindow, _ seat: Int, _ rules: RuleConfig) -> CallOptions {
        // in the order in which they win when only one of them can
        let players = (1...3).map { (window.from + $0) % 4 }
        let others = players.filter { $0 != seat }
        let rons = others.filter { window.answers[$0] == .ron }
        var left = self
        if !rons.isEmpty {
            left.pon = []
            left.kan = []
            left.chi = []
        }
        if others.contains(where: { window.answers[$0] == .pon || window.answers[$0] == .kan }) { left.chi = [] }
        // a third ron can still abort the hand
        let canAbort = rules.tripleRonAbort && others.allSatisfy { window.answers[$0] == nil || window.answers[$0] == .ron }
        if !rules.doubleRon, !canAbort, players.prefix(while: { $0 != seat }).contains(where: rons.contains) { left.ron = false }
        return left
    }
}
