/// The code that players enter to get into the same room.
public enum RoomCode {
    public static let length = 6

    /// Without letters and digits that look alike.
    private static let characters = Array("abcdefghjkmnpqrstuvwxyz23456789")

    static func random() -> String { String((0..<length).map { _ in characters.randomElement()! }) }

    /// The same number for the same code on every device: its FNV-1a hash, in 31 bits.
    static func group(_ code: String) -> Int {
        let hash = code.utf8.reduce(0x811c_9dc5 as UInt32) { ($0 ^ UInt32($1)) &* 0x0100_0193 }
        return Int(hash & 0x7fff_ffff)
    }
}
