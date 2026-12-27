/// Takes the events of a game to its devices. All of them receive them in the same order. Nothing is
/// secret about them: the tiles that a player holds need a key that the player keeps.
@EngineActor
protocol GameBus: AnyObject {
    /// Called with every event, also those of this device, and the peer it comes from.
    var receive: (GameEvent, String) -> Void { get set }

    func send(_ event: GameEvent)
    func close()
}

/// For a game in which this device plays for everybody.
@EngineActor
final class LocalBus: GameBus {
    var receive: (GameEvent, String) -> Void = { _, _ in }
    private let peer: String
    private var waiting: [GameEvent] = []
    private var isDelivering = false

    init(peer: String) {
        self.peer = peer
    }

    /// What is sent while an event is being received waits for its turn.
    func send(_ event: GameEvent) {
        waiting.append(event)
        guard !isDelivering else { return }
        isDelivering = true
        while !waiting.isEmpty { receive(waiting.removeFirst(), peer) }
        isDelivering = false
    }

    func close() {
        receive = { _, _ in }
    }
}
