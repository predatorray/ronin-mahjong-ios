/// One of the 136 tiles: 0...135. Four tiles in a row are of the same kind.
public typealias TileID = Int

/// What is printed on a tile: 0...33.
///
///     0-8    characters 1-9  (m)
///     9-17   circles 1-9     (p)
///     18-26  bamboo 1-9      (s)
///     27-30  east, south, west, north    (1z-4z)
///     31-33  white, green, red dragon    (5z-7z)
public typealias TileKind = Int

enum Tile {
    static let count = 136

    static func kind(_ id: TileID) -> TileKind { id >> 2 }

    /// The first copy of each 5 is the red five.
    static func isRed(_ id: TileID) -> Bool { id == 16 || id == 52 || id == 88 }

    /// The number of tiles of each kind.
    static func counts(_ tiles: some Sequence<TileID>) -> [Int] {
        var counts = [Int](repeating: 0, count: Kind.count)
        for tile in tiles { counts[kind(tile)] += 1 }
        return counts
    }
}

enum Kind {
    static let count = 34
    static let east = 27
    static let north = 30
    static let white = 31
    static let green = 32
    static let red = 33
    static let terminalsAndHonors = [0, 8, 9, 17, 18, 26, 27, 28, 29, 30, 31, 32, 33]

    static func isHonor(_ kind: TileKind) -> Bool { kind >= east }
    static func isWind(_ kind: TileKind) -> Bool { (east...north).contains(kind) }
    static func isDragon(_ kind: TileKind) -> Bool { kind >= white }
    static func isTerminal(_ kind: TileKind) -> Bool { !isHonor(kind) && (kind % 9 == 0 || kind % 9 == 8) }
    static func isTerminalOrHonor(_ kind: TileKind) -> Bool { isHonor(kind) || isTerminal(kind) }
    static func isSimple(_ kind: TileKind) -> Bool { !isTerminalOrHonor(kind) }

    static func isFive(_ kind: TileKind) -> Bool { !isHonor(kind) && kind % 9 == 4 }

    /// 2, 3, 4, 6 and 8 of bamboo, and the green dragon.
    static func isAllGreen(_ kind: TileKind) -> Bool { [19, 20, 21, 23, 25, green].contains(kind) }

    /// 0 = characters, 1 = circles, 2 = bamboo, 3 = honors.
    static func suit(_ kind: TileKind) -> Int { kind / 9 }

    /// The dora that an indicator of this kind points to.
    static func dora(indicatedBy kind: TileKind) -> TileKind {
        if isDragon(kind) { return white + (kind - white + 1) % 3 }
        if isWind(kind) { return east + (kind - east + 1) % 4 }
        return kind / 9 * 9 + (kind % 9 + 1) % 9
    }

    /// Such as "5p" or "1z".
    static func name(_ kind: TileKind) -> String {
        "\(kind % 9 + 1)" + ["m", "p", "s", "z"][suit(kind)]
    }
}
