import Foundation

/// The link that invites to a room. It opens the app, which then joins. Rooms pass it on through the
/// share sheet and as a QR code.
///
/// The scheme is registered in Info.plist. An https link would need the Associated Domains
/// entitlement, which Apple gives only to paid developer accounts.
enum Invite {
    static let scheme = "roninmahjong"
    /// The shortest code a room can have.
    static let shortest = 3

    static func link(_ room: String) -> URL { URL(string: "\(scheme)://room/\(room)")! }

    /// The room that a link or a scanned QR code leads to: one of the app or of the web version.
    /// nil for anything else.
    static func room(in text: String) -> String? {
        let ours = text.lowercased().hasPrefix("\(scheme):") || text.contains("#/room/") || text.contains("#/host/")
        guard ours, let code = linked(text), code.count >= shortest else { return nil }
        return code
    }

    /// The room code in what somebody typed or pasted: a bare code, a link, or a message with a link.
    static func code(in text: String) -> String {
        linked(text) ?? clean(text)
    }

    private static func linked(_ text: String) -> String? {
        guard let path = text.range(of: "/room/") ?? text.range(of: "/host/") else { return nil }
        return clean(text[path.upperBound...].prefix(while: allowed))
    }

    private static func clean<S: StringProtocol>(_ text: S) -> String {
        String(text.lowercased().filter(allowed).prefix(16))
    }

    private static func allowed(_ c: Swift.Character) -> Bool {
        c.isASCII && (c.isLetter || c.isNumber)
    }
}
