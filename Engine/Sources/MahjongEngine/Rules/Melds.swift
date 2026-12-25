public enum MeldKind: String, Codable, Sendable { case chi, pon, daiminkan, ankan, kakan }

/// Tiles that a player has laid open, or a closed kan.
struct DeclaredMeld: Codable, Equatable, Sendable {
    var kind: MeldKind
    /// The places of the tiles in the deck, in the order of `tiles`.
    var positions: [Int]
    var tiles: [TileID]
    /// The tile from another player, and who that was.
    var calledTile: TileID?
    var from: Int?
    /// The tile that made a pon a kan.
    var addedTile: TileID?

    var isKan: Bool { kind != .chi && kind != .pon }
    var isOpen: Bool { kind != .ankan }
    /// The lowest kind in it.
    var lowest: TileKind { tiles.map(Tile.kind).min()! }
}

extension [DeclaredMeld] {
    /// Whether nothing was called, so that the hand counts as closed.
    var areClosed: Bool { allSatisfy { !$0.isOpen } }
}
