#if canImport(GameKit)
import DandelionMesh
import Foundation
import GameKit

/// Finds the others in a room through Game Center. The player has to be signed in.
///
/// Game Center knows no room codes. But it only brings those together who search in the same player
/// group, which is a number, so the code is turned into one.
public struct GameKitRoomFinder: RoomFinder {
    public init() {}

    public func meet(in room: String) async throws -> any Meeting {
        let match = try await withTaskCancellationHandler {
            try await GKMatchmaker.shared().findMatch(for: .init(room: room, players: 4))
        } onCancel: {
            GKMatchmaker.shared().cancel()
        }
        return GameKitMeeting(room: room, match: match)
    }
}

private final class GameKitMeeting: Meeting, @unchecked Sendable {
    let transport: any Transport
    private let room: String
    private let match: GKMatch

    init(room: String, match: GKMatch) {
        self.room = room
        self.match = match
        transport = GameKitTransport(match: match)
    }

    func admit(_ count: Int) async throws {
        try await GKMatchmaker.shared().addPlayers(to: match, matchRequest: .init(room: room, players: count + 1))
    }

    func stopAdmitting() {
        GKMatchmaker.shared().finishMatchmaking(for: match)
    }
}

extension GKMatchRequest {
    fileprivate convenience init(room: String, players: Int) {
        self.init()
        minPlayers = 2
        maxPlayers = players
        playerGroup = RoomCode.group(room)
    }
}
#endif
