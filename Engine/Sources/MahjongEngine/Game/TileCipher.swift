import BigInt
import Foundation
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif

// How the players deal without a dealer they would have to trust (mental poker):
//
// 1. Each player in turn encrypts and shuffles the deck. Nobody knows the order then.
// 2. Each player in turn replaces that encryption with a key of its own for every tile, and publishes
//    a fingerprint of each key.
// 3. A tile is known to whoever has the keys of all four players to it. To deal it, the other three
//    publish theirs, so that only the player who holds it can see it. To discard it, that player
//    publishes the last one. The fingerprints prove that they are the right ones.
// 4. After the hand everybody publishes the seed that all their keys come from. So every device can
//    repeat what each player did, and see who has changed the deck, if anybody has.
//
// This is fair as long as no two players work together: they could tell each other their tiles, as at
// a real table.
//
// The encryption has to give the same result in whatever order the four keys are applied. That is what
// a key exchange does (X25519): a tile is a point on Curve25519, and a key is a number to multiply it
// by. Nobody can tell which of two points belongs to a tile, or has any use for comparing them.

/// A tile in the deck, in an encrypted form: the x-coordinate of a point.
struct Card: RawRepresentable, Codable, Hashable, Sendable {
    let rawValue: Data

    static let size = 32

    /// The tiles before anybody has encrypted them, by ``TileID``. They come from a hash, so that nobody
    /// knows anything that connects one with another.
    static let tiles: [Card] = concurrentMap(0..<Tile.count) { tile in
        // any point will do that is on the curve, and that encryption can be taken off again
        let probe = TileKey(rawValue: Data(SHA256.hash(data: Data("ronin probe".utf8))))
        let inverse = probe.inverse
        for attempt in 0... {
            let hash = Card(rawValue: Data(SHA256.hash(data: Data("ronin tile \(tile), \(attempt)".utf8))))
            let card = hash.multiplied(by: probe)
            if card.multiplied(by: probe).multiplied(by: inverse) == card { return card }
        }
        fatalError("every other hash is on the curve")
    }

    /// All zero if this is not a proper point. That is never a tile.
    func multiplied(by key: TileKey) -> Card {
        typealias Curve = Curve25519.KeyAgreement
        guard let key = try? Curve.PrivateKey(rawRepresentation: key.rawValue),
              let point = try? Curve.PublicKey(rawRepresentation: rawValue),
              let product = try? key.sharedSecretFromKeyAgreement(with: point) else {
            return Card(rawValue: Data(count: Card.size))
        }
        return Card(rawValue: product.withUnsafeBytes { Data($0) })
    }
}

/// The key of one player to one tile: multiplying the card by it takes the player's encryption off.
struct TileKey: RawRepresentable, Codable, Equatable, Sendable {
    let rawValue: Data

    /// The number of points that the tiles are among.
    private static let order = BigUInt(1) << 252 + BigUInt("27742317777372353535851937790883648493")

    init(rawValue: Data) {
        self.rawValue = rawValue
    }

    /// One of the many keys that come from a seed.
    init(seed: SymmetricKey, _ purpose: String) {
        rawValue = Data(HMAC<SHA256>.authenticationCode(for: Data(purpose.utf8), using: seed))
    }

    func fingerprint(at position: Int) -> Data {
        Data(SHA256.hash(data: Data("ronin key \(position):".utf8) + rawValue))
    }

    /// The key that undoes what this one does.
    var inverse: TileKey { TileKey.inverses(of: [self])[0] }

    /// Inverting a number takes much longer than multiplying. So this only inverts the product of all, and
    /// takes the others out of it one by one.
    static func inverses(of keys: [TileKey]) -> [TileKey] {
        let numbers = keys.map(\.number)
        var products = [BigUInt(1)]
        for number in numbers { products.append(products.last! * number % order) }
        var rest = products.last!.inverse(order)!
        var inverses = keys
        for i in keys.indices.reversed() {
            inverses[i] = TileKey(inverse: rest * products[i] % order)
            rest = rest * numbers[i] % order
        }
        return inverses
    }

    /// What X25519 multiplies by, times 8.
    private var number: BigUInt {
        // it fixes some bits of every key, so that it is a multiple of 8 between 2^254 and 2^255
        var bytes = [UInt8](rawValue)
        bytes[0] &= 0xf8
        bytes[31] = bytes[31] & 0x7f | 0x40
        return BigUInt(Data(bytes.reversed())) * 8
    }

    private init(inverse: BigUInt) {
        // The opposite point has the same x-coordinate, so the opposite number does just as well. One of
        // the two is large enough. (Chances are 1 in 2^127 that the other one is too large.)
        let half = inverse.bitWidth == 252 ? inverse : TileKey.order - inverse
        let result = (half * 8).serialize()
        rawValue = Data((Data(count: max(0, 32 - result.count)) + result).reversed())
    }
}

struct KeyShare: Codable, Equatable, Sendable {
    /// The place of the tile in the deck.
    var position: Int
    var key: TileKey
}

/// The secret keys of one seat for one hand.
struct SeatKeys: Sendable {
    static let seedSize = 32

    /// Everything else comes from this. Published after the hand.
    let seed: Data
    /// Hides all tiles while the deck is shuffled.
    private let main: TileKey
    /// To the tiles by position, once the deck is in order.
    private let unlocking: [TileKey]

    init() {
        self.init(seed: SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) })
    }

    init(seed: Data) {
        self.seed = seed
        let key = SymmetricKey(data: seed)
        main = TileKey(seed: key, "main")
        unlocking = (0..<Tile.count).map { TileKey(seed: key, "tile \($0)") }
    }

    /// - Parameter order: replaces the random order in tests.
    func shuffle(_ deck: [Card], order: [Int]? = nil) -> [Card] {
        let order = order ?? deck.indices.shuffled()
        return hide(order.map { deck[$0] })
    }

    /// What the shuffle does to the tiles, without changing their order.
    func hide(_ deck: [Card]) -> [Card] { concurrentMap(deck) { $0.multiplied(by: main) } }

    func lock(_ deck: [Card]) -> [Card] {
        let locking = TileKey.inverses(of: unlocking)
        return concurrentMap(Array(unhide(deck).enumerated())) { position, card in
            card.multiplied(by: locking[position])
        }
    }

    /// Whether the seat has made one deck out of the other with these keys.
    func hasLocked(_ old: [Card], into new: [Card]) -> Bool {
        let opened = concurrentMap(Array(new.enumerated())) { position, card in
            card.multiplied(by: unlocking[position])
        }
        return opened == unhide(old)
    }

    private func unhide(_ deck: [Card]) -> [Card] {
        let inverse = main.inverse
        return concurrentMap(deck) { $0.multiplied(by: inverse) }
    }

    func share(_ position: Int) -> KeyShare { KeyShare(position: position, key: unlocking[position]) }

    var fingerprints: [Data] { unlocking.enumerated().map { $1.fingerprint(at: $0) } }
}

extension SeatKeys: Codable {
    init(from decoder: any Decoder) throws {
        self.init(seed: try decoder.singleValueContainer().decode(Data.self))
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(seed)
    }
}
