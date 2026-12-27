#if canImport(Network)
import DandelionMesh
import Foundation

/// Finds the other devices with Bonjour, in the same network or by direct Wi-Fi.
///
/// iOS and macOS ask the player for permission the first time. The Info.plist of the app has to name the
/// service.
public struct LocalRoomNetwork: RoomNetwork {
    private static let serviceType = "_ronin-mahjong._tcp"

    public init() {}

    public func enter(_ room: String, as identity: MeshIdentity) -> any RoomTransport {
        LocalNetworkTransport(serviceType: LocalRoomNetwork.serviceType, identity: identity, group: room)
    }

    public enum Search: Equatable, Sendable {
        case found([NearbyRoom])
        case failed(RoomProblem)
    }

    /// The rooms that others nearby have opened. Looks for them until nobody reads this any more.
    public static func rooms() -> AsyncStream<Search> {
        AsyncStream { continuation in
            let search = Task {
                for await result in LocalNetworkTransport.nearbyPeers(serviceType: serviceType) {
                    switch result {
                    case .success(let peers): continuation.yield(.found(peers.compactMap(NearbyRoom.init)))
                    case .failure(let error): continuation.yield(.failed(RoomProblem(error)))
                    }
                }
            }
            continuation.onTermination = { _ in search.cancel() }
        }
    }
}

extension LocalNetworkTransport: RoomTransport {
    public func announce(_ notice: RoomNotice?) { setAttributes(notice?.attributes ?? [:]) }
}

extension NearbyRoom {
    /// nil if this is not the host, or somebody who only says so.
    init?(_ peer: LocalNetworkPeer) {
        guard let notice = RoomNotice(peer.attributes), RoomCode.room(of: peer.id) == peer.group else { return nil }
        self.init(code: peer.group, notice: notice)
    }
}
#endif
