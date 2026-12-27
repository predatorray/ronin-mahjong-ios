import DandelionMesh
import Foundation

/// Lets the mesh of a game use the connections of the room.
///
/// A mesh drops a peer for good when it hears that the connection was lost. So it does not hear about
/// it: the room connects again, and the mesh sends once more what did not arrive. It is only told when
/// a bot takes over from the player.
final class GameLink: Transport, @unchecked Sendable {
    /// The number of the game, which goes with every message.
    let game: UInt8
    let events: AsyncStream<TransportEvent>
    /// Less than what the room's transport can take, because the room adds something.
    let maximumMessageSize = 16 * 1024

    private let continuation: AsyncStream<TransportEvent>.Continuation
    private let lock = NSLock()
    /// How to reach the members who are here.
    private var routes: [String: any Transport] = [:]
    private var removed: Set<String> = []

    init(game: UInt8) {
        self.game = game
        (events, continuation) = AsyncStream.makeStream()
    }

    func connect(_ member: String, over transport: any Transport) {
        let isWelcome = lock.withLock {
            guard !removed.contains(member) else { return false }
            routes[member] = transport
            return true
        }
        // the mesh ignores it if it already knows
        if isWelcome { continuation.yield(.connected(member)) }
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
        try lock.withLock({ routes[member] })?.send(Room.gameMessage(data, game: game), to: member)
    }

    func close() {
        continuation.finish()
    }
}

/// Takes the events of an online game to its devices, which agree on their order.
@EngineActor
final class MeshBus: GameBus {
    var receive: (GameEvent, String) -> Void = { _, _ in }
    /// Called when all players have been connected.
    var ready: () -> Void = {}
    /// Called when another device has got other events than this one. Somebody's app is not the real one.
    var disagreed: () -> Void = {}

    private let mesh: Mesh<GameEvent>
    private var task: Task<Void, Never>?

    init(link: GameLink, identity: MeshIdentity, members: Set<String>) {
        mesh = Mesh(
            transport: link, identity: identity, peers: Set(members.map(PeerID.init(rawValue:))),
            configuration: MeshConfiguration(quorum: .remainingPeers))
        task = Task { [weak self, mesh] in
            await mesh.start()
            for await event in mesh.events { self?.handle(event) }
        }
    }

    func send(_ event: GameEvent) {
        Task { [mesh] in try? await mesh.send(event) }
    }

    func close() {
        task?.cancel()
        Task { [mesh] in await mesh.close() }
    }

    private func handle(_ event: MeshEvent<GameEvent>) {
        switch event {
        case .ready: ready()
        case .message(let message): receive(message.content, message.sender.rawValue)
        case .disagreement: disagreed()
        default: break
        }
    }
}
