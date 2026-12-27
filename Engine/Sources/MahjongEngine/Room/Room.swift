import DandelionMesh
import Foundation

/// The other devices in an online room.
///
/// All of them are connected with each other. The host decides about the room: who sits where, by which
/// rules, and when the game starts. It tells the others with a ``RoomState``. What happens in the game
/// does not go this way. The game uses a mesh, in which the host is a player like any other
/// (MeshBus.swift).
@EngineActor
final class Room {
    struct Member: Equatable, Sendable {
        /// The ``PeerID`` of the device, which stays the same after a lost connection.
        var id: String
        var name: String
        var avatar: String
    }

    struct RoomState: Codable, Equatable, Sendable {
        var lobby = Lobby()
        /// The game that is going on.
        var start: GameStart?
        /// The members who have lost their seat: the host has freed it, or a bot has taken over.
        var removed: Set<String> = []
    }

    enum Message: Codable {
        case hello(version: Int, name: String, avatar: String)
        /// From the host.
        case state(RoomState)
        /// The game that the host has told the sender about. So a host cannot tell everybody something
        /// else.
        case started(GameStart)
    }

    /// What a message starts with, to tell the room from the game.
    private enum Channel: UInt8 { case room, game }

    /// Devices with different versions cannot play together.
    static let version = 2

    let code: String
    let me: Member
    let isHost: Bool
    private(set) var state: RoomState?
    /// The other members who are here.
    private(set) var members: [Member] = []
    private(set) var problem: RoomProblem? {
        didSet { if problem != oldValue { changed() } }
    }
    var changed: () -> Void = {}

    private let network: any RoomNetwork
    private let identity: MeshIdentity
    /// How long a guest searches before the player hears that there may not be such a room.
    private let patience: Duration
    private var transport: (any RoomTransport)?
    private var tasks: [Task<Void, Never>] = []
    private var gameLink: GameLink?
    /// The game that the host has told the others about, by member.
    private var claims: [String: GameStart] = [:]

    /// - Parameters:
    ///   - code: the room to visit; nil opens a new one.
    ///   - state: what a new room starts with.
    init(
        code: String?, name: String, avatar: String, state: RoomState, network: any RoomNetwork, patience: Duration
    ) {
        identity = MeshIdentity()
        self.code = code ?? RoomCode.room(of: identity.id)
        isHost = code == nil
        me = Member(id: identity.id.rawValue, name: name, avatar: avatar)
        self.state = isHost ? state : nil
        self.network = network
        self.patience = patience
    }

    /// Connects, or connects again.
    func open() {
        close()
        problem = nil
        let transport = network.enter(code, as: identity)
        self.transport = transport
        tasks = [
            Task { [weak self] in
                for await event in transport.events {
                    guard !Task.isCancelled else { return }
                    self?.handle(event)
                }
            },
            Task { [weak self, patience] in
                try? await Task.sleep(for: patience)
                guard !Task.isCancelled, let self else { return }
                if state == nil, problem == nil { problem = .notFound }
            },
        ]
        follow()
    }

    /// Hangs up, so that the others notice at once. The room can be opened again.
    func close() {
        tasks.forEach { $0.cancel() }
        tasks = []
        transport?.close()
        transport = nil
        guard !members.isEmpty else { return }
        for member in members { gameLink?.pause(member.id) }
        members = []
        changed()
    }

    /// Closes the room for a reason that the player has to know.
    func leave(_ problem: RoomProblem) {
        close()
        if gameLink == nil { state = nil }
        self.problem = problem
    }

    func isHere(_ member: String) -> Bool { member == me.id || members.contains { $0.id == member } }

    // MARK: The host

    private func isHost(_ member: String) -> Bool { RoomCode.room(of: PeerID(rawValue: member)) == code }

    /// Tells the others about a change.
    func update(_ change: (inout RoomState) -> Void) {
        guard isHost, var new = state else { return }
        change(&new)
        guard new != state else { return }
        state = new
        for member in members { send(.state(new), to: member.id) }
        follow()
        changed()
    }

    // MARK: The game

    /// Connects the players of the game, including those who are away right now.
    func openGame() -> MeshBus? {
        guard let start = state?.start else { return nil }
        let link = GameLink(game: start.number)
        gameLink = link
        connectGame()
        return MeshBus(link: link, identity: identity, members: start.members)
    }

    private func connectGame() {
        guard let gameLink, let transport, let start = state?.start else { return }
        for member in members where start.members.contains(member.id) { gameLink.connect(member.id, over: transport) }
    }

    // MARK: Changes

    /// Does what follows from the state and from who is here.
    private func follow() {
        guard let transport else { return }
        guard let state else { return transport.setSearching(true) }
        state.removed.forEach { gameLink?.remove($0) }
        if state.removed.contains(me.id) { return leave(.removed) }
        if let start = state.start {
            guard start.members.contains(me.id) else { return leave(.alreadyStarted) }
            transport.setSearching(!start.members.subtracting(state.removed).allSatisfy(isHere))
        } else {
            transport.setSearching(true)
            let isFull = state.lobby.seat(of: me.id) == nil && state.lobby.freeSeat == nil
            if isFull, !isHost { problem = .full } else if problem == .full { problem = nil }
        }
        if isHost {
            transport.announce(state.start != nil ? nil : RoomNotice(
                host: me.name, avatar: me.avatar, freeSeats: state.lobby.seats.count { $0 == nil }))
        }
    }

    private func handle(_ event: TransportEvent) {
        switch event {
        case .connected(let id):
            if case .unavailable = problem { problem = nil }
            send(.hello(version: Room.version, name: me.name, avatar: me.avatar), to: id)
        case .disconnected(let id):
            guard let i = members.firstIndex(where: { $0.id == id }) else { return }
            members.remove(at: i)
            gameLink?.pause(id)
            follow()
            changed()
        case .received(let data, let id):
            receive(data, from: id)
        case .failed(let error):
            // whoever is connected already does not have to find anybody
            if isHost ? members.isEmpty : state == nil { problem = RoomProblem(error) }
        }
    }

    // MARK: Messages

    private func send(_ message: Message, to member: String) {
        guard let transport, let data = try? Room.data(message) else { return }
        try? transport.send(data, to: member)
    }

    nonisolated static func data(_ message: Message) throws -> Data {
        Data([Channel.room.rawValue]) + (try JSONEncoder().encode(message))
    }

    nonisolated static func gameMessage(_ data: Data, game: UInt8) -> Data { Data([Channel.game.rawValue, game]) + data }

    private func receive(_ data: Data, from id: String) {
        let content = data.dropFirst()
        switch data.first.flatMap(Channel.init) {
        case .game:
            guard let gameLink, content.first == gameLink.game else { return }
            gameLink.receive(Data(content.dropFirst()), from: id)
        case .room:
            guard let message = try? JSONDecoder().decode(Message.self, from: content) else { return }
            receive(message, from: id)
        case nil: return
        }
    }

    private func receive(_ message: Message, from id: String) {
        switch message {
        case .hello(let version, let name, let avatar):
            guard version == Room.version else {
                if isHost(id) { leave(.otherVersion) }
                return
            }
            guard !isHere(id) else { return }
            members.append(Member(id: id, name: Player.limited(name), avatar: avatar))
            members.sort { $0.id < $1.id }
            if let start = state?.start { send(.started(start), to: id) }
            if isHost, let state { send(.state(state), to: id) }
            connectGame()
            follow()
            changed()

        case .state(let new):
            guard isHost(id) else { return }
            let isStarted = new.start != nil && new.start != state?.start
            state = new
            if isStarted, let start = new.start {
                for member in members { send(.started(start), to: member.id) }
                if !isConfirmed { return leave(.tampered) }
            }
            if problem == .notFound { problem = nil }
            follow()
            changed()

        case .started(let start):
            claims[id] = start
            if !isConfirmed { leave(.tampered) }
        }
    }

    /// Whether the other players of the game have heard the same about it. Those with another number may
    /// only be late. This device does not play with them.
    private var isConfirmed: Bool {
        guard let start = state?.start else { return true }
        return start.members.compactMap { claims[$0] }.allSatisfy { $0.number != start.number || $0 == start }
    }
}
