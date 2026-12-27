import DandelionMesh
import Foundation
@testable import MahjongEngine

/// Connects devices in memory, by the same rules as the local network.
final class TestNetwork: RoomNetwork, @unchecked Sendable {
    private let lock = NSRecursiveLock()
    private var devices: [TestTransport] = []
    private var isDown = false

    func enter(_ room: String, as identity: MeshIdentity) -> any RoomTransport {
        let device = TestTransport(name: identity.id.rawValue, room: room, network: self)
        lock.withLock {
            devices.append(device)
            if !isDown { others(of: device).forEach { connect($0, device) } }
        }
        return device
    }

    /// The rooms that can be entered, by code.
    var notices: [String: RoomNotice] {
        lock.withLock { Dictionary(uniqueKeysWithValues: devices.compactMap { device in device.notice.map { (device.room, $0) } }) }
    }

    /// Whether anybody in the room is still looking for others.
    func isSearching(in room: String) -> Bool { lock.withLock { devices.contains { $0.room == room && $0.isSearching } } }

    /// Interrupts all connections, or connects everybody again.
    func setDown(_ isDown: Bool) {
        lock.withLock {
            guard isDown != self.isDown else { return }
            self.isDown = isDown
            for (i, device) in devices.enumerated() {
                for other in devices[..<i] where other.room == device.room {
                    if isDown { disconnect(other, device) } else { connect(other, device) }
                }
            }
        }
    }

    private func others(of device: TestTransport) -> [TestTransport] {
        devices.filter { $0 !== device && $0.room == device.room }
    }

    private func connect(_ a: TestTransport, _ b: TestTransport) {
        a.yield(.connected(b.name))
        b.yield(.connected(a.name))
    }

    private func disconnect(_ a: TestTransport, _ b: TestTransport) {
        a.yield(.disconnected(b.name))
        b.yield(.disconnected(a.name))
    }

    fileprivate func send(_ data: Data, from sender: TestTransport, to name: String) {
        lock.withLock {
            guard !isDown, devices.contains(where: { $0 === sender }) else { return }
            others(of: sender).first { $0.name == name }?.yield(.received(data, from: sender.name))
        }
    }

    fileprivate func change(_ change: () -> Void) { lock.withLock(change) }

    fileprivate func remove(_ device: TestTransport) {
        lock.withLock {
            guard devices.contains(where: { $0 === device }) else { return }
            if !isDown { others(of: device).forEach { $0.yield(.disconnected(device.name)) } }
            devices.removeAll { $0 === device }
        }
    }
}

final class TestTransport: RoomTransport, @unchecked Sendable {
    let name: String
    let room: String
    let events: AsyncStream<TransportEvent>
    let maximumMessageSize = 32 * 1024
    // only used while holding the lock of the network
    fileprivate var notice: RoomNotice?
    fileprivate var isSearching = true
    private let network: TestNetwork
    private let continuation: AsyncStream<TransportEvent>.Continuation

    init(name: String, room: String, network: TestNetwork) {
        self.name = name
        self.room = room
        self.network = network
        (events, continuation) = AsyncStream.makeStream()
    }

    func send(_ data: Data, to name: String) throws {
        precondition(data.count <= maximumMessageSize)
        network.send(data, from: self, to: name)
    }

    func announce(_ notice: RoomNotice?) { network.change { self.notice = notice } }
    func setSearching(_ isSearching: Bool) { network.change { self.isSearching = isSearching } }

    func close() {
        network.remove(self)
        continuation.finish()
    }

    fileprivate func yield(_ event: TransportEvent) { continuation.yield(event) }
}

/// A network that does not work.
struct NoRooms: RoomNetwork {
    struct Failure: LocalizedError {
        var errorDescription: String? { "no network" }
    }

    func enter(_ room: String, as identity: MeshIdentity) -> any RoomTransport { Broken() }

    private final class Broken: RoomTransport {
        let maximumMessageSize = 100
        let events = AsyncStream<TransportEvent> { $0.yield(.failed(Failure())) }
        func send(_ data: Data, to peer: String) throws {}
        func announce(_ notice: RoomNotice?) {}
        func setSearching(_ isSearching: Bool) {}
        func close() {}
    }
}
