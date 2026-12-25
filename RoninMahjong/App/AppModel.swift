import Foundation
import MahjongEngine
import Observation
import UIKit

/// The state of the app: the player's settings, what the engine last reported, and what is open.
@MainActor
@Observable
final class AppModel {
    /// A panel over the current screen.
    enum Panel: Equatable {
        case characters, join, scan, invite, settings, about, rules, menu
        case seat(Int)
        case offline(Int)
        case newGame(Start)
        case leaveLobby
        case endGame
    }

    /// The ways into a game.
    enum Start: Equatable {
        case local, host
        case join(String)
    }

    var settings: AppSettings {
        didSet {
            guard settings != oldValue else { return }
            settings.save()
            configure()
            updateMusic()
        }
    }

    private(set) var snapshot: Snapshot?
    private(set) var saved: SavedGame?
    /// False while the splash screen is up.
    private(set) var started = false
    var panel: Panel?
    /// Why the player cannot play online.
    var signInProblem: GameCenter.Problem?

    /// What the player wanted to do when that came up.
    private var failedStart: Start?

    // play aids, reset with every hand
    var autoWin = false
    var noCalls = false

    /// Play the music without a game, so that the player hears what they choose in the settings.
    var previewsMusic = false {
        didSet { updateMusic() }
    }

    let feedback = Feedback()
    private let music = MusicPlayer()
    let engine: Engine
    let agents = AgentModel()
    private let gameCenter = GameCenter()
    /// Signs the player in to Game Center and then opens the room.
    private var signIn: Task<Void, Never>?
    private var engineUp = false
    /// The room of an invitation that was opened before the app was ready to join it.
    private var invited: String?
    private var backgroundedAt: Date?
    private var backgroundTask = UIBackgroundTaskIdentifier.invalid

    init(settings: AppSettings = .load()) {
        self.settings = settings
        engine = Engine(storage: AppModel.savedGame, finder: GameKitRoomFinder(), model: AppleLanguageModel())
        configure()
        Task { [weak self, updates = engine.updates] in
            for await update in updates { self?.received(update) }
        }
    }

    /// Where the engine keeps a game that the player left.
    private static var savedGame: URL? {
        try? FileManager.default
            .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appending(path: "game.json")
    }

    /// Get ready for the home page: its art, and the engine, which knows whether there is a game to
    /// continue. The home page also works before the engine does, so do not wait for that forever.
    func start() async {
        let opened = Date()
        await Art.preload(HomeView.art(character, language))
        // long enough to see the logo rather than a flicker
        while Date().timeIntervalSince(opened) < (engineUp ? 0.9 : 6) {
            try? await Task.sleep(for: .milliseconds(50))
            if Task.isCancelled { return }
        }
        started = true
        followInvite()
    }

    var language: Language { settings.language ?? .detect() }
    var localizer: Localizer { Localizer(language: language) }
    var character: Character { .find(settings.avatar) }
    var playerName: String { settings.name.isEmpty ? localizer("home.defaultName") : settings.name }
    var table: TableState? { snapshot?.table }
    var isSigningIn: Bool { signIn != nil }

    // MARK: - Getting into a game and out of it

    /// Start a game, after asking when that would discard a saved one.
    func begin(_ start: Start) {
        if saved != nil {
            panel = .newGame(start)
        } else {
            open(start)
        }
    }

    /// Go to the room that somebody invited to, from wherever the player is in the app.
    func join(_ room: String) {
        if let snapshot, snapshot.room == room {
            if snapshot.problem?.isFinal == true { open(.join(room)) } else { panel = nil }
        } else if snapshot == nil, saved?.room == room {
            // joining anew would give up the player's seat
            panel = nil
            resume()
        } else if snapshot.map({ wouldEnd($0) }) ?? (saved != nil) {
            panel = .newGame(.join(room))
        } else {
            open(.join(room))
        }
    }

    /// Whether leaving now ends a game, or the room of others.
    private func wouldEnd(_ snapshot: Snapshot) -> Bool {
        switch snapshot.screen {
        case .connecting: return false
        case .lobby: return snapshot.isHost && snapshot.connected > 1
        case .table: return snapshot.table?.final == nil && snapshot.problem?.isFinal != true
        }
    }

    /// The system opened the app with a link. That can also be what starts the app.
    func opened(_ url: URL) {
        guard let room = Invite.room(in: url.absoluteString) else { return }
        // The link can come before the scene becomes active. Do what that does first: afterwards it
        // would open the connection to the new room once more.
        foregrounded()
        invited = room
        followInvite()
    }

    private func followInvite() {
        // only the engine knows whether there is a saved game
        guard started, engineUp, let room = invited else { return }
        invited = nil
        join(room)
    }

    func open(_ start: Start) {
        panel = nil
        cancelSignIn()
        switch start {
        case .local: engine.send(.local)
        case .host: openOnline(start, .host)
        case .join(let room): openOnline(start, .join(room: room))
        }
    }

    private func openOnline(_ start: Start, _ command: EngineCommand) {
        guard !gameCenter.isReady else { return engine.send(command) }
        signIn = Task {
            let problem = await gameCenter.signIn()
            guard !Task.isCancelled else { return }
            signIn = nil
            signInProblem = problem
            if problem == nil { engine.send(command) } else { failedStart = start }
        }
    }

    func cancelSignIn() {
        signIn?.cancel()
        signIn = nil
        signInProblem = nil
        failedStart = nil
    }

    func retrySignIn() {
        if let failedStart { open(failedStart) }
    }

    func resume() {
        engine.send(.resume)
    }

    func leave() {
        panel = nil
        engine.send(.leave)
    }

    func pause() {
        panel = nil
        engine.send(.pause)
    }

    func reconnect() {
        engine.send(.reconnect)
    }

    /// Change the rules of the room, and remember them for the next one.
    func setRules(_ rules: RuleConfig) {
        settings.rules = rules
        engine.send(.setRules(rules))
    }

    // MARK: - Playing

    func act(_ action: TableAction) {
        guard let prompt = table?.prompt else { return }
        engine.send(.act(prompt: prompt.id, action))
    }

    func ready() {
        engine.send(.ready)
    }

    // MARK: - The engine

    private func configure() {
        let names = Dictionary(uniqueKeysWithValues: Character.all.map { ($0.id, $0.name(language)) })
        engine.send(.configure(EngineSettings(
            name: playerName, avatar: settings.avatar, botNames: names, rules: settings.rules,
            botPace: settings.botSpeed.pace, autoRiichiDiscard: settings.autoRiichiDiscard)))
    }

    private func received(_ update: EngineUpdate) {
        saved = update.saved
        let old = snapshot, new = update.snapshot
        if new != old { snapshot = new }
        if let new { changed(from: old, to: new) }
        if new?.screen != old?.screen { updateMusic() }
        if new == nil, panel.map({ $0 == .menu || $0 == .rules || $0 == .invite || $0 == .leaveLobby || $0 == .endGame }) ?? false { panel = nil }
        UIApplication.shared.isIdleTimerDisabled = new != nil
        if !engineUp {
            engineUp = true
            followInvite()
        }
    }

    private func changed(from old: Snapshot?, to new: Snapshot) {
        // the last seat was taken, or the game has started
        if panel == .invite, new.lobby?.seats.contains(where: { $0 == nil }) != true { panel = nil }
        for call in new.calls where !(old?.calls.contains { $0.id == call.id } ?? false) {
            guard let table = new.table, let line = Character.Line(rawValue: call.line.rawValue) else { continue }
            feedback.speak(table.seats[call.seat].player.avatar, line, settings)
            feedback.play(.call, settings)
        }
        guard let table = new.table else { return }
        guard let before = old?.table, before.hand == table.hand else {
            autoWin = false
            noCalls = false
            return
        }
        let discards = { (t: TableState) in t.seats.reduce(0) { $0 + $1.discards.count } }
        if discards(table) > discards(before) { feedback.play(.discard, settings) }
        if table.seats[0].drawn != nil, before.seats[0].drawn == nil { feedback.play(.draw, settings) }
        if table.result != nil, before.result == nil {
            if case .newGame = panel {} else { panel = nil }
            if table.result?.wins.contains(where: { $0.seat == 0 }) ?? false { feedback.play(.win, settings) }
        }
        if let prompt = table.prompt, prompt.id != before.prompt?.id { asked(prompt) }
    }

    /// The engine waits for a decision: take the ones the player has decided in advance.
    private func asked(_ prompt: Prompt) {
        if autoWin, prompt.tsumo { return act(.tsumo) }
        if autoWin, prompt.ron { return act(.ron) }
        if noCalls, prompt.kind == .call, !prompt.ron { return act(.pass) }
        if prompt.kind == .call || prompt.tsumo { feedback.play(.turn, settings) }
    }

    /// Music plays during a game, as long as the app is on the screen.
    private func updateMusic() {
        if settings.music, settings.musicVolume > 0, backgroundedAt == nil, snapshot?.screen == .table || previewsMusic {
            music.play(settings.musicTrack, volume: Float(settings.musicVolume))
        } else {
            music.pause()
        }
    }

    // MARK: - Background

    /// iOS suspends the app within seconds. Hang up online games before that, so that the others
    /// notice at once; `foregrounded` opens the connection again.
    func backgrounded() {
        backgroundedAt = Date()
        updateMusic()
        guard snapshot?.mode == .online, backgroundTask == .invalid else { return }
        backgroundTask = UIApplication.shared.beginBackgroundTask { [weak self] in self?.endBackgroundTask() }
        Task {
            try? await Task.sleep(for: .seconds(8))
            guard backgroundedAt != nil else { return endBackgroundTask() }
            engine.send(.suspend)
            try? await Task.sleep(for: .seconds(1))
            endBackgroundTask()
        }
    }

    func foregrounded() {
        guard backgroundedAt != nil else { return }
        backgroundedAt = nil
        updateMusic()
        engine.send(.foreground)
    }

    private func endBackgroundTask() {
        guard backgroundTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTask)
        backgroundTask = .invalid
    }
}

extension RoomProblem {
    /// The player is out, and waiting does not help.
    var isFinal: Bool {
        switch self {
        case .alreadyStarted, .removed, .otherVersion: return true
        case .notFound, .unavailable: return false
        }
    }
}
