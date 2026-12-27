import Foundation

/// How far a hand is from winning. The tiles are given by the number of each kind; tiles in declared
/// melds are not among them, only the number of the melds is.
enum Shanten {
    /// The number of tiles to exchange until the hand is ready: 0 = ready, -1 = complete.
    static func of(_ counts: [Int], melds: Int = 0) -> Int {
        let standard = standard(counts, melds: melds)
        return melds > 0 ? standard : min(standard, sevenPairs(counts), thirteenOrphans(counts))
    }

    static func isComplete(_ counts: [Int], melds: Int = 0) -> Bool {
        of(counts, melds: melds) == -1
    }

    /// The kinds that complete a hand. A fifth copy of a tile does not exist, so a hand that waits for
    /// nothing else is not ready.
    static func waits(_ counts: [Int], melds: Int = 0) -> [TileKind] {
        var counts = counts
        return (0..<Kind.count).filter { kind in
            guard counts[kind] < 4 else { return false }
            counts[kind] += 1
            defer { counts[kind] -= 1 }
            return isComplete(counts, melds: melds)
        }
    }

    /// How many tiles bring a hand closer to winning.
    /// - Parameter visible: how many copies of each kind the player sees, in the hand or elsewhere.
    static func usefulTiles(_ counts: [Int], melds: Int, visible: [Int]) -> (shanten: Int, count: Int) {
        let now = of(counts, melds: melds)
        var counts = counts
        var useful = 0
        for kind in 0..<Kind.count where counts[kind] < 4 && visible[kind] < 4 {
            counts[kind] += 1
            if of(counts, melds: melds) < now { useful += 4 - visible[kind] }
            counts[kind] -= 1
        }
        return (now, useful)
    }

    // MARK: The three forms of a hand

    /// Four sets and a pair. Every suit is looked at on its own, and the best results are combined.
    static func standard(_ counts: [Int], melds: Int) -> Int {
        let suits = [0..<9, 9..<18, 18..<27, 27..<34].map { Suit.of(counts[$0]) }
        var best = 8
        func evaluate(_ blocks: [Blocks], pair: Int) {
            for block in blocks {
                let sets = min(block.sets + melds, 4)
                best = min(best, 8 - 2 * sets - min(block.partial, 4 - sets) - pair)
            }
        }
        evaluate(suits.reduce([Blocks()]) { combined($0, $1.withoutPair) }, pair: 0)
        for k in suits.indices where !suits[k].withPair.isEmpty {
            let blocks = suits.indices.reduce([Blocks()]) {
                combined($0, $1 == k ? suits[$1].withPair : suits[$1].withoutPair)
            }
            evaluate(blocks, pair: 1)
        }
        return best
    }

    static func sevenPairs(_ counts: [Int]) -> Int {
        let kinds = counts.count { $0 > 0 }
        let pairs = counts.count { $0 >= 2 }
        return 6 - pairs + max(0, 7 - kinds)
    }

    static func thirteenOrphans(_ counts: [Int]) -> Int {
        let kinds = Kind.terminalsAndHonors.count { counts[$0] > 0 }
        let hasPair = Kind.terminalsAndHonors.contains { counts[$0] >= 2 }
        return 13 - kinds - (hasPair ? 1 : 0)
    }

    // MARK: Suits

    /// Sets, and groups that need one more tile to be a set.
    private struct Blocks: Hashable {
        var sets = 0
        var partial = 0
    }

    private struct Suit {
        /// The best ways to split the suit. None is better than another in every respect.
        var withoutPair: [Blocks]
        /// The same after taking a pair out.
        var withPair: [Blocks]

        /// Suits repeat all the time while a hand is played.
        private final class Cache: @unchecked Sendable {
            private let lock = NSLock()
            private var suits: [Int: Suit] = [:]

            func suit(_ key: Int, make: () -> Suit) -> Suit {
                if let known = lock.withLock({ suits[key] }) { return known }
                let suit = make()
                lock.withLock {
                    if suits.count > 200_000 { suits.removeAll() }
                    suits[key] = suit
                }
                return suit
            }
        }

        private static let cache = Cache()

        static func of(_ slice: ArraySlice<Int>) -> Suit {
            // the honors are only 7 kinds: the first digit tells them from a suit
            let key = slice.reduce(slice.count == 9 ? 1 : 2) { $0 * 5 + $1 }
            return cache.suit(key) {
                var counts = Array(slice)
                let withoutPair = split(&counts)
                var withPair: [Blocks] = []
                for i in counts.indices where counts[i] >= 2 {
                    counts[i] -= 2
                    withPair += split(&counts)
                    counts[i] += 2
                }
                return Suit(withoutPair: withoutPair, withPair: best(withPair))
            }
        }

        private static func split(_ counts: inout [Int]) -> [Blocks] {
            let hasRuns = counts.count == 9
            var results: Set<Blocks> = []

            func take(_ counts: inout [Int], from start: Int, _ blocks: Blocks) {
                guard let i = (start..<counts.count).first(where: { counts[$0] > 0 }) else {
                    results.insert(blocks)
                    return
                }
                /// Goes on without the tiles at these places.
                func without(_ counts: inout [Int], _ places: [Int], sets: Int = 0, partial: Int = 0) {
                    for place in places { counts[place] -= 1 }
                    take(&counts, from: i, Blocks(sets: blocks.sets + sets, partial: blocks.partial + partial))
                    for place in places { counts[place] += 1 }
                }
                let next = hasRuns && i + 1 < 9 && counts[i + 1] > 0
                let afterNext = hasRuns && i + 2 < 9 && counts[i + 2] > 0
                if counts[i] >= 3 { without(&counts, [i, i, i], sets: 1) }
                if next, afterNext { without(&counts, [i, i + 1, i + 2], sets: 1) }
                if counts[i] >= 2 { without(&counts, [i, i], partial: 1) }
                if next { without(&counts, [i, i + 1], partial: 1) }
                if afterNext { without(&counts, [i, i + 2], partial: 1) }
                without(&counts, [i])
            }
            take(&counts, from: 0, Blocks())
            return best(results)
        }
    }

    /// Leaves out what is worse than something else.
    private static func best(_ blocks: some Sequence<Blocks>) -> [Blocks] {
        let all = Set(blocks)
        return all.filter { a in !all.contains { $0 != a && $0.sets >= a.sets && $0.partial >= a.partial } }
    }

    private static func combined(_ a: [Blocks], _ b: [Blocks]) -> [Blocks] {
        best(a.flatMap { x in b.map { Blocks(sets: x.sets + $0.sets, partial: x.partial + $0.partial) } })
    }
}
