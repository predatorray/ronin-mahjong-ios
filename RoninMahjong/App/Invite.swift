import Foundation
import MahjongEngine

/// The link that invites to a room. It opens the app, which then joins. Rooms pass it on through the
/// share sheet and as a QR code.
///
/// The scheme is registered in Info.plist. An https link would need the Associated Domains
/// entitlement and a website that names the app.
enum Invite {
    static let scheme = "roninmahjong"

    static func link(_ room: String) -> URL { URL(string: "\(scheme)://room/\(room)")! }

    /// The room that a link or a scanned QR code leads to. nil for anything else.
    static func room(in text: String) -> String? {
        guard text.lowercased().hasPrefix("\(scheme):"), let code = linked(text), isComplete(code) else { return nil }
        return code
    }

    /// The room code in what somebody typed or pasted: a bare code, a link, or a message with a link.
    static func code(in text: String) -> String {
        linked(text) ?? clean(text)
    }

    static func isComplete(_ code: String) -> Bool { code.count == RoomCode.length }

    private static func linked(_ text: String) -> String? {
        guard let path = text.range(of: "://room/") else { return nil }
        return clean(text[path.upperBound...].prefix(while: allowed))
    }

    private static func clean<S: StringProtocol>(_ text: S) -> String {
        String(text.lowercased().filter(allowed).prefix(16))
    }

    private static func allowed(_ c: Swift.Character) -> Bool {
        c.isASCII && (c.isLetter || c.isNumber)
    }
}
