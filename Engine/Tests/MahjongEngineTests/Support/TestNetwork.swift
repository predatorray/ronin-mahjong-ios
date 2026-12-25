import DandelionMesh
import Foundation
@testable import MahjongEngine

/// Brings devices together in memory, by the same rules as Game Center.
final class TestNetwork: RoomFinder, @unchecked Sendable {
    /// Only touched while holding the lock of the network.
    fileprivate final class Match: @unchecked Sendable {
        let room: String
        var members: [TestTransport] = []
        /// How many more may come in.
        var free = 0
        var admissions: [CheckedContinuation<Void, any Error>] = []

        init(room: String) {
            self.room = room
        }
    }

    private struct Search {
        var id: UUID
        var room: String
        var continuation: CheckedContinuation<any Meeting, any Error>
    }

    private let lock = NSRecursiveLock()
    private var searches: [Search] = []
    private var matches: [Match] = []
    private var isDown = false

    func meet(in room: String) async throws -> any Meeting {
        let id = UUID()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                lock.withLock {
                    guard !Task.isCancelled, !isDown else { return continuation.resume(throwing: CancellationError()) }
                    searches.append(Search(id: id, room: room, continuation: continuation))
                    bringTogether(room)
                }
            }
        } onCancel: {
            lock.withLock {
                guard let i = searches.firstIndex(where: { $0.id == id }) else { return }
                searches.remove(at: i).continuation.resume(throwing: CancellationError())
            }
        }
    }

    /// Ends all connections. Nobody finds anybody until the network is back.
    func setDown(_ isDown: Bool) {
        lock.withLock {
            self.isDown = isDown
            if isDown { matches.flatMap(\.members).forEach(leave) }
        }
    }

    private func bringTogether(_ room: String) {
        if !matches.contains(where: { $0.room == room && $0.free > 0 }), searches.count(where: { $0.room == room }) >= 2 {
            let match = Match(room: room)
            match.free = 2
            matches.append(match)
        }
        for match in matches where match.room == room {
            while match.free > 0, let i = searches.firstIndex(where: { $0.room == room }) {
                match.free -= 1
                let transport = TestTransport(network: self, match: match)
                for other in match.members {
                    other.yield(.connected(transport.name))
                    transport.yield(.connected(other.name))
                }
                match.members.append(transport)
                searches.remove(at: i).continuation.resume(returning: TestMeeting(own: transport))
                match.admissions.forEach { $0.resume() }
                match.admissions = []
            }
        }
    }

    fileprivate func admit(_ count: Int, to match: Match) async throws {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                lock.withLock {
                    guard !Task.isCancelled else { return continuation.resume(throwing: CancellationError()) }
                    match.free = count
                    match.admissions.append(continuation)
                    bringTogether(match.room)
                }
            }
        } onCancel: {
            stopAdmitting(to: match)
        }
    }

    fileprivate func stopAdmitting(to match: Match) {
        lock.withLock {
            match.free = 0
            match.admissions.forEach { $0.resume(throwing: CancellationError()) }
            match.admissions = []
        }
    }

    fileprivate func send(_ data: Data, from sender: TestTransport, to name: String) {
        lock.withLock {
            guard sender.match.members.contains(where: { $0 === sender }) else { return }
            sender.match.members.first { $0.name == name }?.yield(.received(data, from: sender.name))
        }
    }

    fileprivate func leave(_ transport: TestTransport) {
        lock.withLock {
            guard let i = transport.match.members.firstIndex(where: { $0 === transport }) else { return }
            transport.match.members.remove(at: i)
            for other in transport.match.members { other.yield(.disconnected(transport.name)) }
            transport.finish()
        }
    }
}

private struct TestMeeting: Meeting {
    let own: TestTransport
    var transport: any Transport { own }

    func admit(_ count: Int) async throws { try await own.network.admit(count, to: own.match) }
    func stopAdmitting() { own.network.stopAdmitting(to: own.match) }
}

private final class TestTransport: Transport, @unchecked Sendable {
    let name = String(UUID().uuidString.prefix(4))
    let events: AsyncStream<TransportEvent>
    let maximumMessageSize = 32 * 1024
    let network: TestNetwork
    let match: TestNetwork.Match
    private let continuation: AsyncStream<TransportEvent>.Continuation

    init(network: TestNetwork, match: TestNetwork.Match) {
        self.network = network
        self.match = match
        (events, continuation) = AsyncStream.makeStream()
    }

    func send(_ data: Data, to name: String) throws {
        precondition(data.count <= maximumMessageSize)
        network.send(data, from: self, to: name)
    }

    func close() { network.leave(self) }
    func yield(_ event: TransportEvent) { continuation.yield(event) }
    func finish() { continuation.finish() }
}
