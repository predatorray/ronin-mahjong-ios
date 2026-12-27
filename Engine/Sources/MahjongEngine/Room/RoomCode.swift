import DandelionMesh
import Foundation
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif

/// The code that players enter to get into the same room.
public enum RoomCode {
    public static let length = 6

    /// Without letters and digits that look alike.
    private static let characters = Array("abcdefghjkmnpqrstuvwxyz23456789")

    /// The code of the room that a device hosts. It is made of the device's ID, which nobody can copy.
    /// So whoever knows the code also knows whom to believe about the room.
    static func room(of host: PeerID) -> String {
        var number = SHA256.hash(data: Data("ronin room \(host.rawValue)".utf8)).prefix(8).reduce(0 as UInt64) { $0 << 8 | UInt64($1) }
        return String((0..<length).map { _ in
            let (rest, digit) = number.quotientAndRemainder(dividingBy: UInt64(characters.count))
            number = rest
            return characters[Int(digit)]
        })
    }
}
