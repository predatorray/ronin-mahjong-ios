/// What an AI agent gets to read. The model on a phone is small: it cannot count tiles, but it can
/// weigh a few options that are explained to it. So we do the counting, leave out the moves that make
/// no sense, and put the rest in words as a short numbered list. Everything here comes from what the
/// seat itself can see.
struct AgentPrompt {
    struct Choice<Action> {
        var label: String
        var action: Action
    }

    let game: GameState
    let seat: Int
    let hand: [HeldTile]

    private var h: HandState { game.hand! }
    private var own: HandState.Seat { h.seats[seat] }
    private var isThreatened: Bool { !h.threats(to: seat).isEmpty }
    private func tile(_ position: Int) -> TileID { hand.first { $0.position == position }!.tile }
    private func shanten(without positions: [Int] = [], melds: Int) -> Int {
        Shanten.of(Tile.counts(hand.filter { !positions.contains($0.position) }.map(\.tile)), melds: melds)
    }

    // MARK: Words

    private static let personas = [
        "sakura": "Sakura, cheerful and optimistic; you love bright, valuable hands",
        "yuki": "Yuki, calm and calculating; you hardly ever discard a winning tile",
        "rin": "Rin, bold and direct; you push every hand like a duel",
        "akane": "Akane, an energetic showoff; you love riichi and big scores",
        "mei": "Mei, sly and analytical; you weigh speed against safety",
        "hana": "Hana, playful; you like open hands and quick wins",
        "kaede": "Kaede, a mischievous trickster; you like to surprise the others",
        "aoi": "Aoi, laid-back; you play fast and steady",
    ]

    static func instructions(_ avatar: String) -> String {
        """
        You are \(personas[avatar] ?? "an experienced player").
        You play Japanese riichi mahjong against three opponents and want the highest score.
        You get the state of the table and a numbered list of choices. Answer with the number of the best choice.
        Rules of thumb:
        - Declare riichi when it is offered, unless very few winning tiles are left.
        - If nobody has declared riichi, discard the tile that leaves the fewest steps to ready and the most useful tiles.
        - If an opponent has declared riichi and you are 2 or more steps from ready, discard a safe tile.
        - Call a tile only for a fast or valuable hand. A hand that has called cannot declare riichi.
        - Keep dora tiles: each one makes a win more valuable.
        If two choices are about equally good, choose the one that suits your personality.
        Tiles: 1m to 9m are characters, 1p to 9p circles, 1s to 9s bamboo. Winds and dragons are written out.
        """
    }

    private static let winds = ["East", "South", "West", "North"]
    private static let honors = winds + ["White dragon", "Green dragon", "Red dragon"]

    private func name(kind: TileKind) -> String {
        Kind.isHonor(kind) ? AgentPrompt.honors[kind - Kind.east] : Kind.name(kind)
    }

    private func name(_ tile: TileID) -> String {
        (Tile.isRed(tile) ? "red " : "") + name(kind: Tile.kind(tile))
    }

    private func list(_ tiles: [TileID]) -> String { tiles.sorted().map { name($0) }.joined(separator: ", ") }

    private func distance(_ shanten: Int) -> String {
        switch shanten {
        case ..<0: "complete"
        case 0: "ready"
        case 1: "1 step from ready"
        default: "\(shanten) steps from ready"
        }
    }
    private func safety(_ value: Int) -> String {
        switch value {
        case 95...: "safe"
        case 60...: "fairly safe"
        case 35...: "risky"
        default: "very risky"
        }
    }

    private func player(_ other: Int) -> String {
        ["You", "Right player", "Opposite player", "Left player"][(other - seat + 4) % 4]
    }

    // MARK: The table

    func text(_ options: TurnOptions, _ choices: [Choice<TurnAction>]) -> String {
        let drawn = hand.first { $0.position == options.drawn }
        return text(drawn.map { "You drew \(name($0.tile))." } ?? "You called a tile and have to discard one.", choices)
    }

    func text(_ options: CallOptions, _ choices: [Choice<CallAction>]) -> String {
        text("\(player(options.from)) discarded \(name(options.tile)). You can call it.", choices)
    }

    private func text<Action>(_ event: String, _ choices: [Choice<Action>]) -> String {
        let labels = choices.enumerated().map { "\($0 + 1). \($1.label)" }
        return (table + [event, "", "Choices:"] + labels + ["", "Which choice is best?"]).joined(separator: "\n")
    }

    private var table: [String] {
        let score = game.scores[seat]
        let place = ["1st", "2nd", "3rd", "4th"][game.scores.count { $0 > score }]
        let dora = Set(h.dora).sorted().map { name(kind: $0) }.joined(separator: ", ")
        var lines = [
            "\(AgentPrompt.winds[game.roundWind]) round, hand \(game.kyoku). You are \(AgentPrompt.winds[(seat - h.dealer + 4) % 4]). \(h.tilesLeft) tiles left to draw.",
            "You are \(place) with \(score) points. The best score is \(game.scores.max()!).",
            "Dora: \(dora.isEmpty ? "none" : dora), and every red 5.",
            "Your hand: \(list(hand.map(\.tile)))",
        ]
        for (other, state) in h.seats.enumerated() {
            let melds = state.melds.map { "[\(list($0.tiles))]" }.joined(separator: " ")
            if other == seat {
                if !melds.isEmpty { lines.append("Your called tiles: \(melds)") }
                continue
            }
            var facts: [String] = []
            if state.hasRiichi {
                facts.append("DECLARED RIICHI, discarded \(state.discards.map { name($0.tile) }.joined(separator: ", "))")
            }
            if !melds.isEmpty { facts.append("called \(melds)") }
            if !facts.isEmpty { lines.append("\(player(other)): \(facts.joined(separator: "; "))") }
        }
        return lines
    }

    // MARK: Choices

    /// The moves worth thinking about in the player's own turn, without a win.
    func choices(_ options: TurnOptions) -> [Choice<TurnAction>] {
        let now = shanten(melds: own.melds.count)
        let discards = game.evaluatedDiscards(options, seat)
        var choices: [Choice<TurnAction>] = []

        var ready: [DiscardValue] = []
        for position in options.riichi where !ready.contains(where: { name(tile($0.position)) == name(tile(position)) }) {
            guard var value = discards.first(where: { name(tile($0.position)) == name(tile(position)) }), value.useful > 0
            else { continue }
            value.position = position
            ready.append(value)
        }
        for discard in ready.sorted(by: { $0.useful > $1.useful }).prefix(2) {
            choices.append(Choice(
                label: "Declare riichi and discard \(name(tile(discard.position))): ready, \(discard.useful) winning tiles left",
                action: .discard(discard.position, riichi: true)))
        }

        let best = discards.map(\.shanten).min()
        let fast = discards.filter { $0.shanten == best }.sorted { (-$0.useful, $0.value) < (-$1.useful, $1.value) }
        var picked = Array(fast.filter { $0.useful * 2 >= fast[0].useful }.prefix(4))
        if isThreatened {
            let safe = discards.sorted { (-$0.safety, $0.shanten, -$0.useful) < (-$1.safety, $1.shanten, -$1.useful) }
            picked += safe.prefix(3).filter { safe in !picked.contains { $0.position == safe.position } }
        }
        for discard in picked {
            let tile = tile(discard.position)
            var facts = [distance(discard.shanten), "\(discard.useful) \(discard.shanten == 0 ? "winning" : "useful") tiles left"]
            if isThreatened { facts.append(safety(discard.safety)) }
            if Tile.isRed(tile) || h.dora.contains(discard.kind) { facts.append("gives up a dora") }
            choices.append(Choice(
                label: "Discard \(name(tile)): \(facts.joined(separator: ", "))", action: .discard(discard.position)))
        }

        for kan in options.ankan where shanten(without: kan, melds: own.melds.count + 1) <= now {
            choices.append(Choice(
                label: "Closed kan of \(name(tile(kan[0]))): draw an extra tile and reveal a new dora", action: .ankan(kan)))
        }
        if !isThreatened {
            for kan in options.kakan {
                choices.append(Choice(
                    label: "Add \(name(tile(kan))) to your triplet as a kan: draw an extra tile and reveal a new dora",
                    action: .kakan(kan)))
            }
        }
        if options.kyuushu, now >= 3 {
            choices.append(Choice(label: "Abort this hand and deal again: your tiles are poor", action: .kyuushu))
        }
        return choices
    }

    /// The answers worth thinking about when a tile can be called, without a win.
    func choices(_ options: CallOptions) -> [Choice<CallAction>] {
        let melds = own.melds.count
        let now = shanten(melds: melds)
        let closed = own.melds.areClosed ? ", the hand stays closed and can still declare riichi" : ""
        var choices = [Choice(label: "Pass: \(distance(now))\(closed)", action: CallAction.pass)]

        func offer(_ call: String, _ positions: [Int], _ after: Int, _ action: CallAction) {
            let used = positions.map(tile)
            let rest = hand.filter { !positions.contains($0.position) }.map(\.tile)
            let yaku = openYaku(rest, own.melds.map(\.tiles) + [used + [options.tile]])
            let helps = after < now || after == now && call == "pon" && yaku == "value tiles"
            guard let yaku, helps, !isThreatened || after <= 0 else { return }
            choices.append(Choice(
                label: "Call \(call) with \(list(used)): \(distance(after)), can win with \(yaku)", action: action))
        }
        for pon in options.pon { offer("pon", pon, options.shanten(after: pon, melds: melds), .pon(pon)) }
        for chi in options.chi { offer("chi", chi, options.shanten(after: chi, melds: melds), .chi(chi)) }
        // a kan draws a tile, after the others one has to be discarded
        for kan in options.kan { offer("kan", kan, shanten(without: kan, melds: melds + 1), .kan(kan)) }
        return choices
    }

    /// How a hand that has called tiles could still win: it needs a yaku, and a small model tends to
    /// forget that. nil when no way is in sight.
    private func openYaku(_ concealed: [TileID], _ melds: [[TileID]]) -> String? {
        let called = melds.map { $0.map(Tile.kind) }
        let hand = concealed.map(Tile.kind)
        func isTriplet(_ meld: [TileKind]) -> Bool { Set(meld).count == 1 }
        /// One tile still has to be discarded.
        func almostAll(_ fits: (TileKind) -> Bool) -> Bool {
            called.joined().allSatisfy(fits) && hand.count { !fits($0) } <= 1
        }
        if called.contains(where: { isTriplet($0) && game.isYakuhai($0[0], for: seat) }) { return "value tiles" }
        if game.rules.openTanyao, almostAll(Kind.isSimple) { return "all simples" }
        if (0..<3).contains(where: { suit in almostAll { Kind.isHonor($0) || Kind.suit($0) == suit } }) { return "one suit" }
        let groups = Tile.counts(concealed).count { $0 >= 2 } + melds.count
        if called.allSatisfy(isTriplet), groups >= 5 { return "all triplets" }
        return nil
    }
}
