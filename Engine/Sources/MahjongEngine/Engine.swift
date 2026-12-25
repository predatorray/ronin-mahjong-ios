import Foundation

/// What the app asks of the engine.
public enum EngineCommand: Equatable, Sendable {
    /// Has to come before the first game.
    case configure(EngineSettings)
    /// A new game against bots.
    case local
    /// Open a new room.
    case host
    case join(room: String)
    /// Continue the saved game.
    case resume
    case discardSaved
    /// Leave for good.
    case leave
    /// Close the game but keep it, to be continued with `resume`.
    case pause
    case reconnect
    /// About to be suspended by the system.
    case suspend
    case foreground
    case setRules(RuleConfig)
    case setBotLevel(BotLevel)
    case fillBots(BotLevel)
    /// A bot takes a seat. Without an avatar it is one that nobody plays yet.
    case setBot(index: Int, avatar: String?, level: BotLevel)
    case setAgent(index: Int, avatar: String?)
    case openSeat(index: Int)
    case start
    case act(prompt: Int, TableAction)
    /// Seen the result of the hand.
    case ready
    case replaceWithBot(seat: Int)
}

/// What the engine tells the app after every change.
public struct EngineUpdate: Equatable, Sendable {
    /// nil when no game is open.
    public var snapshot: Snapshot?
    /// A game that can be continued.
    public var saved: SavedGame?
}

/// The game without its looks: rules, bots, the fair deal and the online rooms.
///
/// The app sends commands, which are carried out in order, and shows the latest update.
public final class Engine: Sendable {
    /// Can be read once. The first update tells whether there is a saved game.
    public let updates: AsyncStream<EngineUpdate>
    private let commands: AsyncStream<EngineCommand>.Continuation

    /// - Parameters:
    ///   - storage: the file for a game that was left; nil keeps nothing.
    ///   - finder: finds the others in a room.
    ///   - model: plays for the AI agents.
    public init(storage: URL?, finder: any RoomFinder, model: any LanguageModel) {
        let (updates, publish) = AsyncStream<EngineUpdate>.makeStream(bufferingPolicy: .bufferingNewest(1))
        let (commands, send) = AsyncStream<EngineCommand>.makeStream()
        self.updates = updates
        self.commands = send
        Task { @EngineActor in
            let core = EngineCore(store: GameStore(file: storage), finder: finder, model: model) { publish.yield($0) }
            for await command in commands { core.handle(command) }
        }
    }

    deinit { commands.finish() }

    public func send(_ command: EngineCommand) {
        commands.yield(command)
    }
}

@EngineActor
final class EngineCore {
    private(set) var session: Session?
    /// An online game that the player has left for a while. It cannot be stored, because the others go
    /// on, so it only lasts as long as the app runs.
    private var paused: Session?
    private var settings: EngineSettings?
    private var isSuspended = false
    private var isPublishing = false
    private var saving: Task<Void, Never>?

    private let store: GameStore
    private let finder: any RoomFinder
    private let model: ModelQueue
    private let cryptography: Cryptography
    private let patience: Duration
    private let publish: (EngineUpdate) -> Void

    init(
        store: GameStore, finder: any RoomFinder, model: any LanguageModel, cryptography: Cryptography = .strong,
        patience: Duration = .seconds(10), publish: @escaping (EngineUpdate) -> Void
    ) {
        self.store = store
        self.finder = finder
        self.model = ModelQueue(model: model)
        self.cryptography = cryptography
        self.patience = patience
        self.publish = publish
        changed()
    }

    func handle(_ command: EngineCommand) {
        switch command {
        case .configure(let settings):
            self.settings = settings
            session?.settings = settings
            paused?.settings = settings
        case .local: open { Session(settings: $0, model: model, cryptography: cryptography) }
        case .host: openRoom(RoomCode.random(), isHost: true)
        case .join(let room): openRoom(room, isHost: false)
        case .resume: resume()
        case .discardSaved:
            guard session == nil else { return }
            quit()
        case .leave: quit()
        case .pause: pause()
        case .reconnect: session?.room?.open()
        case .suspend:
            save()
            guard let room = session?.room else { return }
            isSuspended = true
            room.close()
        case .foreground:
            if isSuspended { session?.room?.open() }
            isSuspended = false
        case .setRules(let rules): session?.editLobby { $0.rules = rules }
        case .setBotLevel(let level): session?.setBotLevel(level)
        case .fillBots(let level): session?.fillWithBots(level)
        case .setBot(let index, let avatar, let level): session?.setBot(index, avatar: avatar, level: level)
        case .setAgent(let index, let avatar): session?.setAgent(index, avatar: avatar)
        case .openSeat(let index): session?.openSeat(index)
        case .start: session?.start()
        case .act(let prompt, let action): session?.human?.answer(prompt, action)
        case .ready: session?.ready()
        case .replaceWithBot(let seat): session?.replaceWithBot(seat)
        }
        changed()
    }

    // MARK: Getting into a game and out of it

    private func open(_ make: (EngineSettings) -> Session) {
        guard let settings else { return }
        quit()
        follow(make(settings))
    }

    private func openRoom(_ code: String, isHost: Bool) {
        open {
            Session(
                settings: $0, model: model, code: code, isHost: isHost, finder: finder, cryptography: cryptography,
                patience: patience)
        }
    }

    private func follow(_ session: Session) {
        self.session = session
        session.changed = { [weak self] in self?.changed() }
    }

    private func resume() {
        guard session == nil, let settings else { return }
        if let paused {
            self.paused = nil
            follow(paused)
            paused.room?.open()
        } else if let stored = store.load() {
            follow(Session(settings: settings, model: model, saved: stored))
        } else {
            store.clear()
        }
    }

    private func pause() {
        save()
        if let session, let room = session.room {
            room.close()
            session.changed = {}
            paused = session
        } else {
            session?.close()
        }
        session = nil
    }

    private func quit() {
        session?.close()
        paused?.close()
        session = nil
        paused = nil
        saving?.cancel()
        store.clear()
    }

    // MARK: Changes

    private var saved: SavedGame? {
        if let paused { return SavedGame(mode: .online, room: paused.room?.code) }
        return store.hasGame ? SavedGame(mode: .local, room: nil) : nil
    }

    /// Publishes what has changed, but only once for everything that happens at the same time.
    private func changed() {
        guard !isPublishing else { return }
        isPublishing = true
        Task {
            isPublishing = false
            saveSoon()
            publish(EngineUpdate(snapshot: session?.snapshot, saved: saved))
        }
    }

    /// The system can end the app at any time.
    private func saveSoon() {
        guard saving == nil, session?.room == nil, session?.game != nil else { return }
        saving = Task {
            try? await Task.sleep(for: .seconds(1))
            saving = nil
            if !Task.isCancelled { save() }
        }
    }

    private func save() {
        guard let session, session.room == nil, let game = session.game else { return }
        if game.state.phase == .ended {
            store.clear()
        } else {
            store.save(StoredGame(state: game.state, keys: game.keys))
        }
    }
}
