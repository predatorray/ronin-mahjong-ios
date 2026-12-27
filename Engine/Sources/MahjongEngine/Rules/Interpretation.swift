/// Three or four tiles of a complete hand.
struct TileSet: Hashable, Sendable {
    enum Shape: Int { case run, triplet, kan }

    var shape: Shape
    /// The lowest kind in it.
    var kind: TileKind
    /// Called, or completed by a ron, which makes a triplet worth less.
    var isOpen = false

    var isTriplet: Bool { shape != .run }
    var kinds: [TileKind] { shape == .run ? [kind, kind + 1, kind + 2] : [kind] }
}

/// What the winning tile completed.
enum WaitShape: Hashable, Sendable {
    /// 23 waiting for 1 and 4
    case twoSided
    /// 24 waiting for 3
    case closed
    /// 12 waiting for 3
    case edge
    /// one of two pairs
    case eitherPair
    /// the pair itself
    case pair
}

/// A way to read a complete hand. Different ways can have different values.
enum Interpretation: Hashable, Sendable {
    case standard(pair: TileKind, sets: [TileSet], wait: WaitShape)
    case sevenPairs
    /// `anyOrphan`: it had one of each kind and waited for all 13 of them.
    case thirteenOrphans(anyOrphan: Bool)

    /// - Parameters:
    ///   - concealed: the tiles in the hand, including the winning one.
    ///   - winningKind: the kind of the winning tile.
    static func all(of concealed: [TileID], melds: [DeclaredMeld], winningKind: TileKind, isRon: Bool) -> [Interpretation] {
        var counts = Tile.counts(concealed)
        var found: [Interpretation] = []
        if melds.isEmpty {
            if Shanten.thirteenOrphans(counts) == -1 {
                counts[winningKind] -= 1
                return [.thirteenOrphans(anyOrphan: Kind.terminalsAndHonors.allSatisfy { counts[$0] == 1 })]
            }
            if counts.count(where: { $0 == 2 }) == 7 { found.append(.sevenPairs) }
        }

        let declared = melds.map { meld in
            TileSet(shape: meld.kind == .chi ? .run : meld.kind == .pon ? .triplet : .kan, kind: meld.lowest, isOpen: meld.isOpen)
        }
        for (pair, sets) in splits(&counts, sets: 4 - melds.count) {
            if pair == winningKind { found.append(.standard(pair: pair, sets: sets + declared, wait: .pair)) }
            // the winning tile can be part of any set that has its kind
            for (i, set) in sets.enumerated() {
                guard let wait = wait(for: winningKind, in: set) else { continue }
                var sets = sets
                if wait == .eitherPair, isRon { sets[i].isOpen = true }
                let reading = Interpretation.standard(pair: pair, sets: sets + declared, wait: wait)
                if !found.contains(reading) { found.append(reading) }
            }
        }
        return found
    }

    private static func wait(for kind: TileKind, in set: TileSet) -> WaitShape? {
        guard set.shape == .run else { return set.kind == kind ? .eitherPair : nil }
        switch kind - set.kind {
        case 0: return set.kind % 9 == 6 ? .edge : .twoSided
        case 1: return .closed
        case 2: return set.kind % 9 == 0 ? .edge : .twoSided
        default: return nil
        }
    }

    /// All ways to split the tiles into sets and a pair.
    private static func splits(_ counts: inout [Int], sets needed: Int) -> [(pair: TileKind, sets: [TileSet])] {
        var results: [(pair: TileKind, sets: [TileSet])] = []
        var seen: Set<[Int]> = []

        func take(_ counts: inout [Int], _ sets: [TileSet], pair: TileKind) {
            guard let i = counts.firstIndex(where: { $0 > 0 }) else {
                // the same sets can be found in another order
                let key = [pair] + sets.map { $0.kind * 3 + $0.shape.rawValue }.sorted()
                if sets.count == needed, seen.insert(key).inserted { results.append((pair, sets)) }
                return
            }
            if counts[i] >= 3 {
                counts[i] -= 3
                take(&counts, sets + [TileSet(shape: .triplet, kind: i)], pair: pair)
                counts[i] += 3
            }
            if !Kind.isHonor(i), i % 9 <= 6, counts[i + 1] > 0, counts[i + 2] > 0 {
                for k in i...i + 2 { counts[k] -= 1 }
                take(&counts, sets + [TileSet(shape: .run, kind: i)], pair: pair)
                for k in i...i + 2 { counts[k] += 1 }
            }
        }
        for pair in counts.indices where counts[pair] >= 2 {
            counts[pair] -= 2
            take(&counts, [], pair: pair)
            counts[pair] += 2
        }
        return results
    }
}
