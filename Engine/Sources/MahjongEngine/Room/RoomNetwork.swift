import DandelionMesh
import Foundation

/// Connects the devices whose players have entered the same room code. In the app that is the local
/// network (LocalRoomNetwork.swift).
public protocol RoomNetwork: Sendable {
    func enter(_ room: String, as identity: MeshIdentity) -> any RoomTransport
}

/// Connects a device with all others in the room, and again whenever a connection is lost, until it is
/// closed. It calls them by their ``PeerID``, and makes sure that it is really theirs.
public protocol RoomTransport: Transport {
    /// What others see of the room before they enter it. nil if they cannot enter.
    func announce(_ notice: RoomNotice?)
    /// Whether to look for others at all. They can still come by themselves.
    func setSearching(_ isSearching: Bool)
}

/// How a room looks from outside.
public struct RoomNotice: Equatable, Sendable {
    public var host: String
    public var avatar: String
    /// How many people can still sit down.
    public var freeSeats: Int
}

/// A room that somebody nearby has opened.
public struct NearbyRoom: Equatable, Identifiable, Sendable {
    public var code: String
    public var notice: RoomNotice
    public var id: String { code }
}

extension RoomNotice {
    private enum Key { static let host = "host", avatar = "avatar", freeSeats = "free" }

    /// For Bonjour, where each of them can have 255 bytes with its key.
    var attributes: [String: String] {
        var name = Player.limited(host)
        while name.utf8.count > 200 { name.removeLast() }
        return [Key.host: name, Key.avatar: avatar, Key.freeSeats: String(freeSeats)]
    }

    init?(_ attributes: [String: String]) {
        guard let host = attributes[Key.host], let avatar = attributes[Key.avatar],
              let freeSeats = attributes[Key.freeSeats].flatMap(Int.init) else { return nil }
        self.init(host: Player.limited(host), avatar: avatar, freeSeats: freeSeats)
    }
}

extension RoomProblem {
    init(_ error: any Error) {
        #if canImport(Network)
        switch error as? LocalNetworkError {
        case .accessDenied:
            self = .accessDenied
            return
        case .system(let error):
            self = .unavailable(error.localizedDescription)
            return
        case nil: break
        }
        #endif
        self = .unavailable(error.localizedDescription)
    }
}
