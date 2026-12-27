import Foundation

/// A game on this device that can be continued after the app was closed.
struct StoredGame: Codable, Sendable {
    var state: GameState
    var keys: [Int: SeatKeys]
}

struct GameStore: Sendable {
    /// nil keeps nothing.
    let file: URL?

    var hasGame: Bool { file.map { FileManager.default.fileExists(atPath: $0.path) } ?? false }

    func save(_ game: StoredGame) {
        guard let file, let data = try? JSONEncoder().encode(game) else { return }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        // if there is no space left, the game goes on but cannot be continued later
        try? data.write(to: file, options: .atomic)
    }

    /// nil if there is none, or if it comes from an incompatible version of the app.
    func load() -> StoredGame? {
        guard let file, let data = try? Data(contentsOf: file) else { return nil }
        return try? JSONDecoder().decode(StoredGame.self, from: data)
    }

    func clear() {
        if let file { try? FileManager.default.removeItem(at: file) }
    }
}
