/// What the devices of a game tell each other.
enum GameMessage: Codable, Sendable {
    case event(GameEvent)
    /// Keys to the tiles in somebody's hand, for the device that plays the seat.
    case keys(hand: Int, from: Int, to: Int, [KeyShare])
}

/// Takes the messages of a game to its devices. All of them receive the events in the same order.
@EngineActor
protocol GameBus: AnyObject {
    /// Called with every message, also those of this device, and the peer it comes from.
    var receive: (GameMessage, String) -> Void { get set }

    /// - Parameter peer: the only one who can read the message; nil for everybody.
    func send(_ message: GameMessage, to peer: String?)
    func close()
}

/// For a game in which this device plays for everybody.
@EngineActor
final class LocalBus: GameBus {
    var receive: (GameMessage, String) -> Void = { _, _ in }
    private let peer: String
    private var waiting: [GameMessage] = []
    private var isDelivering = false

    init(peer: String) {
        self.peer = peer
    }

    /// What is sent while a message is being received waits for its turn.
    func send(_ message: GameMessage, to _: String?) {
        waiting.append(message)
        guard !isDelivering else { return }
        isDelivering = true
        while !waiting.isEmpty { receive(waiting.removeFirst(), peer) }
        isDelivering = false
    }

    func close() {
        receive = { _, _ in }
    }
}
