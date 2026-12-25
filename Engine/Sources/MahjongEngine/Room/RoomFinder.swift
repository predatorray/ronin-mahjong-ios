import DandelionMesh

/// Brings the devices together whose players have entered the same room code. In the app that is Game
/// Center (GameKitRoomFinder.swift).
public protocol RoomFinder: Sendable {
    /// Waits until somebody else with this code is there.
    func meet(in room: String) async throws -> any Meeting
}

/// The connection to the others who have entered the code.
public protocol Meeting: Sendable {
    var transport: any Transport { get }

    /// Lets up to `count` more people in who enter the code. May return before they are here.
    func admit(_ count: Int) async throws
    /// Nobody else is needed.
    func stopAdmitting()
}
