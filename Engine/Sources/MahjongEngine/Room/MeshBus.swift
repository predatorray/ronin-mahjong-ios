import DandelionMesh
import Foundation

/// Lets the mesh of a game use the connections of the room.
///
/// A mesh drops a peer for good when it hears that the connection was lost. So it does not hear about
/// it: the room connects again, and the mesh sends once more what did not arrive. It is only told when
/// a bot takes over from the player.
final class GameLink: Transport, @unchecked Sendable {
    let events: AsyncStream<TransportEvent>
    /// Less than what the room's transport can take, because the room adds something.
    let maximumMessageSize = 16 * 1024

    private struct Route {
        var transport: any Transport
        var name: String
    }

    private let continuation: AsyncStream<TransportEvent>.Continuation
    private let lock = NSLock()
    private var routes: [String: Route] = [:]
    private var removed: Set<String> = []

    init() {
        (events, continuation) = AsyncStream.makeStream()
    }

    func connect(_ member: String, to name: String, over transport: any Transport) {
        let isNew = lock.withLock {
            guard !removed.contains(member) else { return false }
            routes[member] = Route(transport: transport, name: name)
            return true
        }
        // the mesh ignores it if it already knows
        if isNew { continuation.yield(.connected(member)) }
    }

    func pause(_ member: String) {
        lock.withLock { routes[member] = nil }
    }

    func remove(_ member: String) {
        let isNew = lock.withLock {
            routes[member] = nil
            return removed.insert(member).inserted
        }
        if isNew { continuation.yield(.disconnected(member)) }
    }

    func receive(_ data: Data, from member: String) {
        guard lock.withLock({ routes[member] != nil }) else { return }
        continuation.yield(.received(data, from: member))
    }

    func send(_ data: Data, to member: String) throws {
        guard let route = lock.withLock({ routes[member] }) else { return }
        try route.transport.send(Room.gameMessage(data), to: route.name)
    }

    func close() {
        continuation.finish()
    }
}

/// Takes the messages of an online game to its devices, which agree on their order.
@EngineActor
final class MeshBus: GameBus {
    var receive: (GameMessage, String) -> Void = { _, _ in }
    /// Called when all players have been connected.
    var ready: () -> Void = {}

    private let mesh: Mesh<GameMessage>
    private let me: String
    private var members: [PeerID: String] = [:]
    private var task: Task<Void, Never>?

    init(link: GameLink, me: String, playerCount: Int) {
        self.me = me
        mesh = Mesh(transport: link, peerCount: playerCount, configuration: MeshConfiguration(quorum: .remainingPeers))
        task = Task { [weak self, mesh] in
            await mesh.start()
            for await event in mesh.events { await self?.handle(event) }
        }
    }

    func send(_ message: GameMessage, to peer: String?) {
        let recipient = peer.map { peer in members.first { $0.value == peer }?.key }
        Task { [mesh] in
            switch recipient {
            case nil: try? await mesh.send(message)
            case .some(let recipient?): try? await mesh.send(message, to: recipient)
            case .some(nil): break
            }
        }
    }

    func close() {
        task?.cancel()
        Task { [mesh] in await mesh.close() }
    }

    private func handle(_ event: MeshEvent<GameMessage>) async {
        switch event {
        case .ready(let peers):
            for peer in peers { members[peer] = peer == mesh.localPeer ? me : await mesh.transportName(of: peer) }
            ready()
        case .message(let message):
            if let member = members[message.sender] { receive(message.content, member) }
        default: break
        }
    }
}
