import Foundation

extension GameState {
    /// The hand of a player who wins, as it is to be scored.
    func winningHand(_ win: WinRecord, _ concealed: [TileID], in hand: HandState, withUraDora: Bool = false) -> WinningHand {
        WinningHand(
            concealed: concealed,
            melds: hand.seats[win.seat].melds,
            winningTile: win.winningTile,
            isTsumo: win.from == nil,
            seatWind: hand.wind(of: win.seat),
            roundWind: Kind.east + roundWind,
            flags: win.flags,
            dora: hand.dora,
            uraDora: withUraDora ? hand.uraIndicators.map { Kind.dora(indicatedBy: Tile.kind($0)) } : [],
            rules: rules)
    }

    /// Whether a player can win on the tile that can be called.
    func canRon(_ hand: HandState, _ seat: Int, _ concealed: [TileID]) -> Bool {
        guard let window = hand.window, !hand.isFuriten(seat, concealed) else { return false }
        let complete = winningHand(hand.ron(seat, window), concealed + [window.tile], in: hand)
        return complete.score() != nil && (window.source != .ankan || complete.isThirteenOrphans)
    }

    /// Works out the result of the hand and changes the scores.
    /// - Parameter audited: whether all tiles are known.
    mutating func settle(audited: Bool) {
        let hand = self.hand!
        var outcome = HandOutcome(roundWind: roundWind, kyoku: kyoku, honba: honba)
        switch hand.ending! {
        case .wins(let wins):
            for win in wins { settle(win, hand, audited: audited, &outcome) }
        case .draw(let reason):
            outcome.draw = reason
            if reason == .exhaustive { settleDraw(hand, &outcome) }
        }
        if let culprit = hand.culprit {
            // as much as others would have paid for a mangan
            outcome.culprit = culprit
            let penalty = Payment(basePoints: 2000, winnerIsDealer: culprit == hand.dealer, isTsumo: true)
            for seat in GameState.seats where seat != culprit {
                outcome.deltas[seat] += seat == hand.dealer ? penalty.fromDealer : penalty.fromOthers
            }
            outcome.deltas[culprit] -= penalty.total
        }
        for seat in GameState.seats { scores[seat] += outcome.deltas[seat] }
        outcome.scores = scores
        outcome.uraIndicators = audited ? hand.uraIndicators : []
        self.hand!.outcome = outcome
    }

    private mutating func settle(_ win: WinRecord, _ hand: HandState, audited: Bool, _ outcome: inout HandOutcome) {
        let concealed = hand.faces(at: win.tiles)
        guard let score = winningHand(win, concealed, in: hand, withUraDora: audited).score() else { return }
        // only the first winner gets what lies on the table
        let isFirst = outcome.wins.isEmpty
        let honba = isFirst ? self.honba : 0
        let payment = Payment(
            basePoints: score.basePoints, winnerIsDealer: win.seat == hand.dealer, isTsumo: win.from == nil, honba: honba)
        let isLiable = score.entries.contains { $0.yaku == .daisangen || $0.yaku == .daisuushii }
        let liable = isLiable ? hand.seats[win.seat].liable : nil
        if let from = win.from {
            // whoever is liable shares the payment with the player whose tile it was
            let share = liable == nil || liable == from ? 0 : Payment.roundedUp((payment.total - 300 * honba) / 2)
            if let liable { outcome.deltas[liable] -= share }
            outcome.deltas[from] -= payment.total - share
        } else if let liable {
            outcome.deltas[liable] -= payment.total
        } else {
            payTsumo(payment, to: win.seat, hand, &outcome)
        }
        outcome.deltas[win.seat] += payment.total
        if isFirst {
            outcome.deltas[win.seat] += riichiSticks * 1000
            riichiSticks = 0
        }
        outcome.wins.append(.init(
            seat: win.seat, from: win.from, score: score, hand: concealed, winningTile: win.winningTile,
            points: payment.total, liable: liable))
    }

    private func payTsumo(_ payment: Payment, to winner: Int, _ hand: HandState, _ outcome: inout HandOutcome) {
        for seat in GameState.seats where seat != winner {
            outcome.deltas[seat] -= seat == hand.dealer ? payment.fromDealer : payment.fromOthers
        }
    }

    private func settleDraw(_ hand: HandState, _ outcome: inout HandOutcome) {
        outcome.tenpai = GameState.seats.filter { hand.seats[$0].isTenpai == true }
        if rules.nagashiMangan {
            outcome.nagashi = GameState.seats.filter { seat in
                let discards = hand.seats[seat].discards
                return !discards.isEmpty && discards.allSatisfy { $0.calledBy == nil && Kind.isTerminalOrHonor(Tile.kind($0.tile)) }
            }
        }
        if !outcome.nagashi.isEmpty {
            for seat in outcome.nagashi {
                let payment = Payment(basePoints: 2000, winnerIsDealer: seat == hand.dealer, isTsumo: true)
                payTsumo(payment, to: seat, hand, &outcome)
                outcome.deltas[seat] += payment.total
            }
        } else if (1...3).contains(outcome.tenpai.count) {
            for seat in GameState.seats {
                outcome.deltas[seat] += outcome.tenpai.contains(seat)
                    ? 3000 / outcome.tenpai.count : -3000 / (4 - outcome.tenpai.count)
            }
        }
    }

    // MARK: From hand to hand

    /// Goes on after everybody has seen the result: with the next hand, or the end of the game.
    mutating func advance() {
        let dealer = hand!.dealer
        let outcome = hand!.outcome!
        handsPlayed += 1
        let dealerStays = outcome.wins.contains { $0.seat == dealer }
            || outcome.draw != nil && (outcome.draw != .exhaustive || outcome.tenpai.contains(dealer))
        honba = dealerStays || outcome.draw != nil ? honba + 1 : 0

        if rules.bust, scores.contains(where: { $0 < 0 }) { return end() }
        let rounds = rules.length == .east ? 1 : 2
        let isLastHand = roundWind == rounds - 1 && kyoku == 4
        // nobody had enough points after the last hand
        let isExtended = roundWind >= rounds
        let isReached = scores.contains { $0 >= rules.targetPoints }
        if isExtended, isReached { return end() }
        if dealerStays {
            if isLastHand, rules.agariYame, GameState.ranking(scores)[0] == dealer, scores[dealer] >= rules.targetPoints {
                return end()
            }
            return startHand()
        }
        if isLastHand, isReached { return end() }
        if isExtended, kyoku == 4 { return end() }
        if kyoku == 4 {
            kyoku = 1
            roundWind += 1
        } else {
            kyoku += 1
        }
        startHand()
    }

    /// The seats from first to last place. The first dealer has precedence.
    static func ranking(_ scores: [Int]) -> [Int] {
        seats.sorted { (-scores[$0], $0) < (-scores[$1], $1) }
    }

    private mutating func end() {
        let ranking = GameState.ranking(scores)
        scores[ranking[0]] += riichiSticks * 1000
        riichiSticks = 0
        // what everybody paid for the higher target goes to the winner
        let oka = Double((rules.targetPoints - rules.startingPoints) * 4) / 1000
        final = ranking.enumerated().map { rank, seat in
            let points = Double(scores[seat] - rules.targetPoints) / 1000 + Double(rules.uma[rank]) + (rank == 0 ? oka : 0)
            return FinalStanding(seat: seat, rank: rank + 1, score: scores[seat], points: (points * 10 + 0.5).rounded(.down) / 10)
        }
        phase = .ended
    }
}
