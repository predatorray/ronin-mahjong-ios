import Foundation
import Testing
@testable import MahjongEngine

/// Several devices in one room.
@EngineActor
struct OnlineGameTests {
    private let network = TestNetwork()
    private let slowWall = wall(HandTests.slow)

    private func host(_ name: String = "Host") async throws -> TestApp {
        let app = TestApp(name: name, finder: network)
        app.send(.host)
        try await until("the lobby") { app.snapshot?.screen == .lobby }
        return app
    }

    private func guest(_ name: String, in host: TestApp) -> TestApp {
        let app = TestApp(name: name, finder: network)
        app.send(.join(room: host.snapshot!.room!))
        return app
    }

    /// A game of these people and bots.
    private func game(_ names: String..., walls: [Int: [TileID]] = [:]) async throws -> [TestApp] {
        let host = try await host()
        var apps = [host]
        for name in names {
            apps.append(guest(name, in: host))
            try await until("\(name) to sit down") { host.seatNames.contains(name) }
        }
        host.send(.fillBots(.normal))
        try await until("a full table") { host.snapshot!.lobby!.canStart }
        // only the host shuffles by this order; the bots are the host's
        apps.forEach { $0.session.riggedWalls = walls }
        host.send(.start)
        for app in apps { try await until("the tiles") { app.table?.step == .turn || app.table?.step == .calls } }
        return apps
    }

    private func play(_ apps: [TestApp], until what: String, _ condition: @EngineActor () -> Bool) async throws {
        try await until(what) {
            if condition() { return true }
            apps.forEach { $0.play() }
            return false
        }
    }

    // MARK: The lobby

    @Test func aRoomOpensAtOnceWithTheHostInTheFirstSeat() async throws {
        let host = try await host()
        #expect(host.snapshot!.lobby!.seats == [PlayerState(name: "Host", avatar: "yuki", kind: .human, isMe: true), nil, nil, nil])
        #expect(host.snapshots.allSatisfy { $0.screen == .lobby })
        #expect(!host.snapshot!.lobby!.canStart && host.snapshot!.isHost)
        #expect(host.snapshot!.room!.count == 6)
        host.send(.leave)
    }

    @Test func guestsGetASeatAndLoseItWhenTheyLeave() async throws {
        let host = try await host()
        let guests = ["Anna", "Ben"].map { guest($0, in: host) }
        for app in [host] + guests { try await until("both guests") { app.seatNames.count { $0 != nil } == 3 } }
        #expect(guests[0].snapshots[0].screen == .connecting)
        #expect(guests[0].snapshot!.lobby!.seats.first { $0?.isMe == true }??.name == "Anna")
        #expect(guests.allSatisfy { !$0.snapshot!.isHost && !$0.snapshot!.lobby!.canStart })
        var rules = TestApp.rules
        rules.startingPoints = 30_000
        host.send(.setRules(rules))
        try await until("the rules") { guests[1].snapshot!.rules == rules }

        guests[0].send(.leave)
        try await until("the free seat") { !guests[1].seatNames.contains("Anna") && host.snapshot!.connected == 2 }
        // somebody else can come instead
        let late = guest("Carl", in: host)
        try await until("the new guest") { late.seatNames.contains("Carl") && guests[1].seatNames.contains("Carl") }
        for app in [host, guests[1], late] { app.send(.leave) }
    }

    @Test func theHostCanGiveASeatToSomebodyElse() async throws {
        let host = try await host()
        let guest = guest("Anna", in: host)
        try await until("the guest") { host.seatNames[1] == "Anna" }
        host.send(.openSeat(index: 1))
        try await until("the message") { guest.snapshot!.problem == .removed && guest.snapshot!.screen == .connecting }
        try await until("the free seat") { host.seatNames == ["Host", nil, nil, nil] }
        let other = self.guest("Ben", in: host)
        try await until("the other guest") { other.seatNames.count == 4 && other.seatNames[1] == "Ben" }
        // whoever had to leave can come again
        guest.send(.reconnect)
        try await until("the return") { guest.seatNames == ["Host", "Ben", "Anna", nil] }
        for app in [host, guest, other] { app.send(.leave) }
    }

    @Test func aFullRoomLetsNobodyIn() async throws {
        let host = try await host()
        let guest = guest("Anna", in: host)
        try await until("the guest") { host.seatNames[1] == "Anna" }
        host.send(.fillBots(.easy))
        let late = self.guest("Late", in: host)
        try await until("the hint") { late.snapshot?.problem == .notFound }
        #expect(host.snapshot!.connected == 2)
        host.send(.openSeat(index: 2))
        try await until("the free seat") { late.seatNames.count == 4 && late.seatNames[2] == "Late" }
        for app in [host, guest, late] { app.send(.leave) }
    }

    @Test func guestsFindTheRoomBeforeTheHostIsBack() async throws {
        let host = try await host()
        host.send(.suspend)
        // they meet each other first, which is of no use
        let guests = ["Anna", "Ben"].map { guest($0, in: host) }
        try await until("the hint") { guests.allSatisfy { $0.snapshot?.problem == .notFound } }
        #expect(guests[0].snapshot!.screen == .connecting)
        host.send(.foreground)
        for app in [host] + guests { try await until("everybody") { app.seatNames.count { $0 != nil } == 3 } }
        #expect(guests.allSatisfy { $0.snapshot!.problem == nil })
        for app in [host] + guests { app.send(.leave) }
    }

    @Test func aBrokenNetworkIsReported() async throws {
        let app = TestApp(finder: NoRooms())
        app.send(.join(room: "abcdef"))
        try await until("the problem") { app.snapshot?.problem == .unavailable("no network") }
        app.send(.leave)
    }

    // MARK: The game

    @Test func allDevicesSeeTheSameGame() async throws {
        let apps = try await game("Anna", "Ben")
        try await play(apps, until: "the result") { apps.allSatisfy { $0.table!.result != nil } }
        let results = apps.map { $0.table!.result! }
        // every device shows its own player in front
        #expect(Set(apps.map { $0.table!.seats[0].player.name }).count == 3)
        #expect(apps.allSatisfy { $0.table!.seats[0].player.isMe })
        let deltas = zip(apps, results).map { app, result in
            Dictionary(uniqueKeysWithValues: zip(app.table!.seats.map(\.seat), result.deltas))
        }
        #expect(deltas[0] == deltas[1] && deltas[1] == deltas[2])
        for app in apps {
            #expect(app.session.game!.rejections == [])
            for table in app.snapshots.compactMap(\.table) where table.result == nil {
                #expect(table.seats[1...].allSatisfy { $0.hand.allSatisfy { $0.t == nil } })
            }
        }
        // it goes on when everybody has seen the result
        apps[0].send(.ready)
        apps[1].send(.ready)
        try await until("the others") { apps[1].table!.result?.waitingForMe == false }
        #expect(apps[1].table!.hand == 1)
        apps[2].send(.ready)
        try await until("the next hand") { apps.allSatisfy { $0.table!.hand == 2 } }
        apps.forEach { $0.send(.leave) }
    }

    @Test func aGameSurvivesALostConnection() async throws {
        let apps = try await game("Anna", walls: [1: slowWall])
        try await play(apps, until: "some turns") { apps[0].table!.seats[0].discards.count >= 2 }
        network.setDown(true)
        try await until("the loss") { apps.allSatisfy { !$0.snapshot!.linked } }
        #expect(apps[0].table!.seats[1].disconnected)
        for _ in 0..<20 {
            apps.forEach { $0.play() }
            try await Task.sleep(for: .milliseconds(5))
        }
        network.setDown(false)
        try await until("the connection") { apps.allSatisfy { $0.snapshot!.linked } }
        try await play(apps, until: "the result") { apps.allSatisfy { $0.table!.result != nil } }
        #expect(apps.allSatisfy { $0.session.game!.rejections == [] })
        apps.forEach { $0.send(.leave) }
    }

    @Test func aPlayerCanLeaveForAWhile() async throws {
        let apps = try await game("Anna", walls: [1: slowWall])
        apps[1].send(.pause)
        try await until("the home page") { apps[1].updates.last?.saved?.mode == .online && apps[1].snapshot == nil }
        try await until("the empty seat") { apps[0].table!.seats[1].disconnected }
        apps[1].send(.resume)
        try await until("the return") { apps[1].snapshot?.linked == true && !apps[0].table!.seats[1].disconnected }
        try await play(apps, until: "the result") { apps.allSatisfy { $0.table!.result != nil } }
        apps.forEach { $0.send(.leave) }
    }

    @Test func aBotPlaysForSomebodyWhoHasLeft() async throws {
        let apps = try await game("Anna", "Ben", walls: [1: slowWall])
        try await play(apps, until: "some turns") { apps[0].table!.seats[0].discards.count >= 1 }
        apps[1].send(.suspend)
        let rest = [apps[0], apps[2]]
        try await until("the empty seat") { rest.allSatisfy { $0.table!.seats.contains(where: \.disconnected) } }
        apps[0].send(.replaceWithBot(seat: 1))
        // nobody can go on with the tiles of the one who has left
        try await play(rest, until: "the draw") { rest.allSatisfy { $0.table!.result?.draw == .replaced } }
        #expect(apps[0].table!.seats[1].player.name == "Anna (bot)")
        rest.forEach { $0.send(.ready) }
        try await play(rest, until: "the bot's turn") {
            rest.allSatisfy { app in
                app.table!.hand == 2 && app.table!.seats.contains { $0.seat == 1 && !$0.discards.isEmpty }
            }
        }
        // too late
        apps[1].send(.foreground)
        try await until("the message") { apps[1].snapshot!.problem == .removed }
        apps.forEach { $0.send(.leave) }
    }

    @Test func nobodyCanJoinAGameThatHasStarted() async throws {
        let apps = try await game("Anna")
        let code = apps[0].snapshot!.room!
        apps[1].send(.suspend)
        // the host is looking for Anna, and finds somebody else
        let late = TestApp(name: "Late", finder: network)
        late.send(.join(room: code))
        try await until("the message") { late.snapshot?.problem == .alreadyStarted }
        apps[1].send(.foreground)
        try await until("the return") { apps[0].snapshot!.linked && !apps[0].table!.seats[1].disconnected }
        (apps + [late]).forEach { $0.send(.leave) }
    }
}
