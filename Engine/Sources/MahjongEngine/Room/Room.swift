import DandelionMesh
import Foundation

/// The other devices in an online room, and how to stay connected to them.
///
/// All of them look for each other by the code of the room. Connections break, for example when
/// somebody takes a call, so everybody keeps looking for the ones who are missing: the host lets them
/// in again, and the others look for the host.
///
/// The host decides about the room: who sits where, by which rules, and when the game starts. It tells
/// the others with a ``RoomState``. What happens in the game does not go this way. The game uses a mesh,
/// in which the host is a player like any other (MeshBus.swift).
@EngineActor
final class Room {
    struct Member: Codable, Equatable, Sendable {
        /// Random for each visit of the room, but the same after a lost connection.
        var id = UUID().uuidString
        var name: String
        var avatar: String
        var isHost: Bool
    }

    struct RoomState: Codable, Equatable, Sendable {
        var lobby = Lobby()
        /// The game that is going on.
        var start: GameStart?
        /// The members who have lost their seat: the host has freed it, or a bot has taken over.
        var removed: Set<String> = []
    }

    private enum Message: Codable {
        case hello(version: Int, room: String, Member)
        /// From the host.
        case state(RoomState)
    }

    /// What a message starts with, to tell the room from the game.
    private enum Channel: UInt8 { case room, game }

    /// Devices with different versions cannot play together.
    private static let version = 1

    let code: String
    let me: Member
    private(set) var state: RoomState?
    /// The other members who are here.
    private(set) var members: [Member] = []
    private(set) var problem: RoomProblem? {
        didSet { if problem != oldValue { changed() } }
    }
    var changed: () -> Void = {}

    private let finder: any RoomFinder
    private var search: Task<Void, Never>?
    private var admission: Task<Void, any Error>?
    private var meeting: (any Meeting)?
    /// The names that the transport uses for the connected devices, and who they are. They have to
    /// introduce themselves first.
    private var connected: Set<String> = []
    private var introduced: [String: Member] = [:]
    private var gameLink: GameLink?
    /// Whose word counts. Others could pretend to be the host.
    private var hostID: String?
    /// Host: the members who lost their seat in the game, have come back and heard about it.
    private var informed: Set<String> = []

    /// How long to wait for the right people before searching again. Two guests can find each other
    /// without the host.
    private let patience: Duration
    /// How long a guest searches before the player hears that there may not be such a room.
    private var hint: Duration { patience * 3 }

    init(code: String, me: Member, state: RoomState?, finder: any RoomFinder, patience: Duration) {
        self.code = code
        self.me = me
        self.state = state
        self.finder = finder
        self.patience = patience
        hostID = me.isHost ? me.id : nil
    }

    /// Connects, or connects again.
    func open() {
        close()
        problem = nil
        search = Task { [weak self] in await self?.keepConnected() }
    }

    /// Hangs up, so that the others notice at once. The room can be opened again.
    func close() {
        search?.cancel()
        search = nil
        leaveMeeting()
    }

    func isHere(_ member: String) -> Bool { member == me.id || members.contains { $0.id == member } }

    // MARK: The host

    /// Tells the others about a change.
    func update(_ change: (inout RoomState) -> Void) {
        guard me.isHost, var new = state else { return }
        change(&new)
        guard new != state else { return }
        state = new
        followState()
        for name in introduced.keys { send(.state(new), to: name) }
        admitOthers()
        changed()
    }

    // MARK: The game

    /// Connects the players of the game, including those who are away right now.
    func openGame() -> MeshBus? {
        guard let start = state?.start else { return nil }
        let link = GameLink()
        gameLink = link
        connectGame()
        return MeshBus(link: link, me: me.id, playerCount: start.members.count)
    }

    private func connectGame() {
        guard let gameLink, let meeting, let start = state?.start else { return }
        for (name, member) in introduced where start.members.contains(member.id) {
            gameLink.connect(member.id, to: name, over: meeting.transport)
        }
    }

    private func followState() {
        guard let state else { return }
        state.removed.forEach { gameLink?.remove($0) }
        if state.removed.contains(me.id) {
            leave(.removed)
        } else if let start = state.start, !start.members.contains(me.id) {
            leave(.alreadyStarted)
        }
    }

    // MARK: Connecting

    private func leave(_ problem: RoomProblem) {
        close()
        if gameLink == nil { state = nil }
        self.problem = problem
    }

    private func keepConnected() async {
        let hint = Task { [hint] in
            try await Task.sleep(for: hint)
            if state == nil, problem == nil { problem = .notFound }
        }
        defer { hint.cancel() }
        while !Task.isCancelled {
            // a search that does not fail soon works
            let recovery = Task { [patience] in
                try await Task.sleep(for: patience / 5)
                if case .unavailable = problem { problem = nil }
            }
            defer { recovery.cancel() }
            do {
                let meeting = try await finder.meet(in: code)
                if Task.isCancelled { return meeting.transport.close() }
                await stay(in: meeting)
                if Task.isCancelled { return }
                leaveMeeting()
                // not all at the same time
                try? await Task.sleep(for: patience * .random(in: 0.05...0.3))
            } catch {
                if Task.isCancelled { return }
                recovery.cancel()
                problem = .unavailable(error.localizedDescription)
                try? await Task.sleep(for: patience * .random(in: 0.3...0.6))
            }
        }
    }

    /// Whether those are here that this device needs.
    private var isUseful: Bool {
        me.isHost ? !members.isEmpty : members.contains { $0.isHost && (hostID == nil || hostID == $0.id) }
    }

    private func stay(in meeting: any Meeting) async {
        self.meeting = meeting
        let watch = Task { [weak self, patience] in
            let end = ContinuousClock.now + patience
            while true {
                try await Task.sleep(for: patience / 5)
                guard let self else { return }
                // they may not have been able to hear us at first
                connected.subtracting(introduced.keys).forEach(introduce)
                if ContinuousClock.now >= end, !isUseful { return meeting.transport.close() }
            }
        }
        defer { watch.cancel() }
        for await event in meeting.transport.events {
            let wasUseful = isUseful
            switch event {
            case .connected(let name):
                connected.insert(name)
                introduce(to: name)
            case .disconnected(let name):
                connected.remove(name)
                if let member = introduced.removeValue(forKey: name) { gameLink?.pause(member.id) }
            case .received(let data, let name):
                receive(data, from: name)
            case .failed:
                return
            }
            updateMembers()
            if wasUseful, !isUseful { return }
        }
    }

    private func leaveMeeting() {
        stopAdmission()
        meeting?.transport.close()
        meeting = nil
        for member in introduced.values { gameLink?.pause(member.id) }
        connected = []
        introduced = [:]
        updateMembers()
    }

    private func updateMembers() {
        let new = introduced.values.sorted { $0.id < $1.id }
        admitOthers()
        guard new != members else { return }
        members = new
        changed()
    }

    /// Host: lets others in while somebody is missing.
    private func admitOthers() {
        guard me.isHost, let meeting, let state else { return }
        let expected = state.start.map { $0.members.subtracting(informed).count }
            ?? state.lobby.seats.count { $0 == nil || $0?.kind == .human }
        let missing = expected - 1 - connected.count
        guard missing > 0 else { return stopAdmission() }
        guard admission == nil else { return }
        admission = Task { [weak self, patience] in
            try? await meeting.admit(missing)
            // time for them to connect, or for the network to recover
            try await Task.sleep(for: patience / 5)
            self?.admission = nil
            self?.admitOthers()
        }
    }

    private func stopAdmission() {
        guard let admission else { return }
        admission.cancel()
        self.admission = nil
        meeting?.stopAdmitting()
    }

    // MARK: Messages

    private func introduce(to name: String) {
        send(.hello(version: Room.version, room: code, me), to: name)
    }

    private func send(_ message: Message, to name: String) {
        guard let transport = meeting?.transport, let data = try? JSONEncoder().encode(message) else { return }
        try? transport.send(Data([Channel.room.rawValue]) + data, to: name)
    }

    nonisolated static func gameMessage(_ data: Data) -> Data { Data([Channel.game.rawValue]) + data }

    private func receive(_ data: Data, from name: String) {
        let content = data.dropFirst()
        switch data.first.flatMap(Channel.init) {
        case .game:
            if let member = introduced[name] { gameLink?.receive(Data(content), from: member.id) }
        case .room:
            guard let message = try? JSONDecoder().decode(Message.self, from: content) else { return }
            receive(message, from: name)
        case nil: return
        }
    }

    private func receive(_ message: Message, from name: String) {
        switch message {
        case .hello(let version, let room, var member):
            guard room == code, member.id != me.id else { return }
            guard version == Room.version else {
                if member.isHost { leave(.otherVersion) }
                return
            }
            if introduced[name] == nil { introduce(to: name) }
            member.name = String(member.name.prefix(24))
            // after a lost connection, the old one can still seem to be there
            for (old, known) in introduced where known.id == member.id { introduced[old] = nil }
            introduced[name] = member
            if me.isHost, let state {
                send(.state(state), to: name)
                if state.start != nil, state.removed.contains(member.id) { informed.insert(member.id) }
            }
            connectGame()
        case .state(let new):
            guard let sender = introduced[name], sender.isHost, hostID == nil || hostID == sender.id, !me.isHost else { return }
            hostID = sender.id
            state = new
            if problem == .notFound { problem = nil }
            followState()
            changed()
        }
    }
}
