import Foundation

/// How the player likes to play. The app keeps this.
public struct EngineSettings: Equatable, Sendable {
    public var name: String
    public var avatar: String
    /// Character names in the language of the app, for the bots.
    public var botNames: [String: String]
    /// For the games that this player hosts.
    public var rules: RuleConfig
    /// How long bots think on average.
    public var botPace: Duration
    /// Discard without a tap when there is no choice after riichi.
    public var autoRiichiDiscard: Bool

    public init(
        name: String, avatar: String, botNames: [String: String], rules: RuleConfig, botPace: Duration, autoRiichiDiscard: Bool
    ) {
        self.name = name
        self.avatar = avatar
        self.botNames = botNames
        self.rules = rules
        self.botPace = botPace
        self.autoRiichiDiscard = autoRiichiDiscard
    }
}

/// How large the primes are that hide the tiles.
struct Cryptography: Sendable {
    var localBits: Int
    var onlineBits: Int

    /// Nobody can cheat on this device alone, so there it only has to be fast.
    static let strong: Cryptography = {
        #if DEBUG
        // without optimization everything takes about 30 times as long
        Cryptography(localBits: 32, onlineBits: 64)
        #else
        Cryptography(localBits: 64, onlineBits: 256)
        #endif
    }()
    /// For tests.
    static let fast = Cryptography(localBits: 16, onlineBits: 16)
}

/// One game from the lobby to the final standings, against bots on this device or in an online room.
@EngineActor
final class Session {
    var settings: EngineSettings
    /// nil for a game on this device.
    let room: Room?
    /// How this device is called in the game.
    let me: String
    private(set) var game: Game?
    private(set) var calls: [CallState] = []
    /// Fixed walls by the number of the hand, for tests.
    var riggedWalls: [Int: [TileID]] = [:]
    var changed: () -> Void = {}

    private let model: ModelQueue
    private let cryptography: Cryptography
    private var localLobby = Lobby()
    /// What the game on this device was opened with.
    private var opened: GameStart?
    private var bus: MeshBus?
    private var isGameConnected = false
    private var hasSeatedMe = false
    /// The ron on show and those that wait for their turn: several players can win on one discard.
    private var rons: [CallState] = []
    private var lastCall = 0

    /// A new game on this device: the player and three bots.
    init(settings: EngineSettings, model: ModelQueue, cryptography: Cryptography = .strong) {
        self.settings = settings
        self.model = model
        room = nil
        me = "local"
        self.cryptography = cryptography
        localLobby.rules = settings.rules
        localLobby.seats[0] = Player(controller: me, name: settings.name, avatar: settings.avatar, kind: .human)
        for (seat, avatar) in Lobby.avatars.filter({ $0 != settings.avatar }).prefix(3).enumerated() {
            localLobby.seats[seat + 1] = bot(avatar, .normal)
        }
    }

    /// Goes on with a game on this device.
    init(settings: EngineSettings, model: ModelQueue, saved: StoredGame) {
        self.settings = settings
        self.model = model
        room = nil
        me = saved.state.host
        cryptography = .strong
        open(saved.state, keys: saved.keys, over: LocalBus(peer: me))
        game!.resume()
    }

    /// An online room, which this player hosts or visits.
    init(
        settings: EngineSettings, model: ModelQueue, code: String, isHost: Bool, finder: any RoomFinder,
        cryptography: Cryptography = .strong, patience: Duration
    ) {
        self.settings = settings
        self.model = model
        self.cryptography = cryptography
        let member = Room.Member(name: settings.name, avatar: settings.avatar, isHost: isHost)
        me = member.id
        var state = Room.RoomState()
        state.lobby.rules = settings.rules
        room = Room(code: code, me: member, state: isHost ? state : nil, finder: finder, patience: patience)
        room!.changed = { [weak self] in self?.roomChanged() }
        seatMembers()
        room!.open()
    }

    func close() {
        game?.close()
        game = nil
        room?.close()
    }

    var isHost: Bool { room?.me.isHost ?? true }
    var lobby: Lobby { room.map { $0.state?.lobby ?? Lobby() } ?? localLobby }

    /// The seat of the player at this device.
    var mySeat: Int? { game?.state.players.firstIndex { $0.kind == .human && $0.controller == me } }

    /// What the player at this device has to decide.
    var human: HumanPlayer? { mySeat.flatMap { game?.decider(of: $0) as? HumanPlayer } }

    // MARK: Lobby

    /// Host: changes the lobby, unless the game has started.
    func editLobby(_ change: (inout Lobby) -> Void) {
        guard isHost, game == nil else { return }
        if let room {
            room.update { change(&$0.lobby) }
        } else {
            change(&localLobby)
            changed()
        }
    }

    func setBot(_ seat: Int, avatar: String?, level: BotLevel) {
        editLobby { $0.seats[seat] = bot(avatar ?? $0.unusedAvatar, level) }
    }

    func setAgent(_ seat: Int, avatar: String?) {
        editLobby {
            let avatar = avatar ?? $0.unusedAvatar
            $0.seats[seat] = Player(controller: me, name: "\(name(of: avatar)) (AI)", avatar: avatar, kind: .ai)
        }
    }

    func fillWithBots(_ level: BotLevel) {
        editLobby { while let seat = $0.freeSeat { $0.seats[seat] = bot($0.unusedAvatar, level) } }
    }

    func setBotLevel(_ level: BotLevel) {
        editLobby { lobby in
            for seat in lobby.seats.indices where lobby.seats[seat]?.kind == .bot { lobby.seats[seat]!.botLevel = level }
        }
    }

    /// Frees a seat. A player who sat there has to leave the room, so that somebody else can come.
    func openSeat(_ seat: Int) {
        guard game == nil, let player = lobby.seats[seat] else { return }
        if player.kind == .human, player.controller != me { room?.update { $0.removed.insert(player.controller) } }
        editLobby { $0.seats[seat] = nil }
    }

    private func name(of avatar: String) -> String { settings.botNames[avatar] ?? avatar }

    private func bot(_ avatar: String, _ level: BotLevel) -> Player {
        Player(controller: me, name: name(of: avatar), avatar: avatar, kind: .bot, botLevel: level)
    }

    /// Host: gives those who have come a seat, and frees the seats of those who have left.
    private func seatMembers() {
        guard let room, isHost else { return }
        // whoever had to leave can come again
        if game == nil { room.update { $0.removed.formIntersection(room.members.map(\.id)) } }
        editLobby { lobby in
            if !hasSeatedMe {
                hasSeatedMe = true
                lobby.seats[0] = Player(controller: me, name: settings.name, avatar: settings.avatar, kind: .human)
            }
            for (seat, player) in lobby.seats.enumerated() {
                if let player, player.kind == .human, !room.isHere(player.controller) { lobby.seats[seat] = nil }
            }
            for member in room.members where lobby.seat(of: member.id) == nil && room.state?.removed.contains(member.id) == false {
                guard let seat = lobby.freeSeat else { break }
                lobby.seats[seat] = Player(controller: member.id, name: member.name, avatar: member.avatar, kind: .human)
            }
        }
    }

    // MARK: Game

    var canStart: Bool { isHost && game == nil && lobby.freeSeat == nil }

    func start() {
        guard canStart else { return }
        let start = GameStart(host: me, players: lobby.seats.map { $0! }, rules: lobby.rules,
            primeBits: room == nil ? cryptography.localBits : cryptography.onlineBits)
        if let room {
            room.update { $0.start = start }
        } else if let state = start.state {
            open(state, over: LocalBus(peer: me))
            game!.resume()
            changed()
        }
    }

    private func open(_ state: GameState, keys: [Int: SeatKeys] = [:], over bus: any GameBus) {
        let pace = { [weak self] in self?.settings.botPace ?? .zero }
        let game = Game(state: state, keys: keys, peer: me, bus: bus, pace: pace) { [weak self, model] player in
            switch player.kind {
            case .human:
                HumanPlayer(
                    discardsAlone: { self?.settings.autoRiichiDiscard ?? false }, changed: { self?.changed() })
            case .bot: BotPlayer(level: player.botLevel ?? .normal, pace: pace)
            case .ai: AgentPlayer(model: model, avatar: player.avatar, pace: pace)
            }
        }
        game.riggedWalls = riggedWalls
        game.applied = { [weak self] in self?.show($0) }
        game.changed = { [weak self] in self?.changed() }
        self.game = game
    }

    private func roomChanged() {
        seatMembers()
        openOnlineGame()
        changed()
    }

    /// Opens the table as soon as the host has started the game. The others join it one by one.
    private func openOnlineGame() {
        guard let room, room.problem == nil, let start = room.state?.start, start != opened,
              let state = start.state, let bus = room.openGame() else { return }
        opened = start
        game?.close()
        isGameConnected = false
        open(state, over: bus)
        bus.ready = { [weak self] in
            self?.isGameConnected = true
            self?.game?.resume()
        }
    }

    /// Host: a bot plays for somebody who has left.
    func replaceWithBot(_ seat: Int) {
        guard isHost, let room, let game, game.state.players.indices.contains(seat) else { return }
        let player = game.state.players[seat]
        guard player.kind == .human, player.controller != me else { return }
        let bot = Player(
            controller: me, name: "\(player.name) (bot)", avatar: player.avatar, kind: .bot, botLevel: .normal)
        let hasBegun = isGameConnected
        room.update {
            $0.removed.insert(player.controller)
            // nothing has happened so far: start again without them
            if !hasBegun { $0.start?.players[seat] = bot }
        }
        if hasBegun { game.post(.replace(seat: seat, bot)) }
    }

    /// The player has seen the result of the hand.
    func ready() {
        if let mySeat { game?.ready(mySeat) }
    }

    // MARK: Calls

    /// Shows what players say, for a while.
    private func show(_ event: GameEvent) {
        guard case .hand(_, let seat, let event) = event else { return }
        let line: CallState.Line? = switch event {
        case .discard(_, let riichi): riichi ? .riichi : nil
        case .tsumo: .tsumo
        case .ankan, .kakan: .kan
        case .answer(.ron, _): .ron
        case .answer(.pon, _): .pon
        case .answer(.chi, _): .chi
        case .answer(.kan, _): .kan
        default: nil
        }
        guard let line else { return }
        lastCall += 1
        let call = CallState(id: lastCall, seat: seat, line: line)
        if line == .ron {
            rons.append(call)
            guard rons.count == 1 else { return }
        }
        show(call)
    }

    private func show(_ call: CallState) {
        calls.removeAll { $0.seat == call.seat }
        calls.append(call)
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(2600))
            self?.hide(call)
        }
    }

    private func hide(_ call: CallState) {
        calls.removeAll { $0.id == call.id }
        if rons.first?.id == call.id {
            rons.removeFirst()
            // at once, so that the app never sees a moment without calls and opens the result
            if let next = rons.first { show(next) }
        }
        changed()
    }
}
