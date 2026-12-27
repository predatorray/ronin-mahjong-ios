import Foundation
import MentalPokerToolkit
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif

// How the players deal without a dealer they would have to trust:
//
// 1. One of them picks the two primes of the hand.
// 2. Each player encrypts and shuffles the deck. Nobody knows the order then.
// 3. Each player replaces that encryption with a key of its own for every tile, and publishes a
//    fingerprint of each key.
// 4. A tile is seen by whoever has the keys of all four players to it. To deal it, the others give
//    theirs to the player who draws it; to discard it, that player publishes all four. The
//    fingerprints prove that they are the right ones.
// 5. After the hand everybody publishes all keys, which shows whether the deck was complete.

/// The key of one player to one tile.
struct TileKey: Codable, Equatable, Sendable {
    var exponent: Packed
    /// Random bytes that keep others from guessing the key by its fingerprint.
    var salt: Data

    func fingerprint(at position: Int) -> Data {
        var hash = SHA256()
        hash.update(data: Data("ronin:\(position):".utf8))
        hash.update(data: salt)
        hash.update(data: exponent.value.serialize())
        return Data(hash.finalize())
    }
}

struct KeyShare: Codable, Equatable, Sendable {
    /// The place of the tile in the deck.
    var position: Int
    var key: TileKey
}

/// A tile that is shown to everybody.
struct RevealedTile: Codable, Equatable, Sendable {
    var position: Int
    /// The keys of all four players, by seat.
    var keys: [TileKey]
}

/// A big number, stored in few bytes.
struct Packed: Codable, Hashable, Sendable {
    var value: BigUInt

    init(_ value: BigUInt) {
        self.value = value
    }

    init(from decoder: any Decoder) throws {
        value = BigUInt(try decoder.singleValueContainer().decode(Data.self))
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(value.serialize())
    }
}

/// The numbers that stand for the 136 tiles before they are encrypted.
///
/// Encryption does not hide whether a number is a square modulo the primes. So only squares are used:
/// the smallest ones, which all players can find on their own.
struct TileCode: Codable, Equatable, Sendable {
    /// By tile, in ascending order.
    let numbers: [Int]

    init(_ key: PublicKey) {
        var numbers: [Int] = []
        var candidate = 2
        while numbers.count < Tile.count {
            if TileCode.isSquare(candidate, modulo: key.p), TileCode.isSquare(candidate, modulo: key.q) {
                numbers.append(candidate)
            }
            candidate += 1
        }
        self.numbers = numbers
    }

    var deck: [Packed] { numbers.map { Packed(BigUInt($0)) } }

    func tile(_ number: BigUInt) -> TileID? {
        guard number.bitWidth < Int.bitWidth else { return nil }
        return numbers.firstIndex(of: Int(number))
    }

    /// The Legendre symbol, by the law of quadratic reciprocity.
    static func isSquare(_ number: Int, modulo prime: BigUInt) -> Bool {
        var sign = 1
        var number = number
        let twos = number.trailingZeroBitCount
        number >>= twos
        let mod8 = Int(prime % 8)
        if !twos.isMultiple(of: 2), mod8 == 3 || mod8 == 5 { sign = -sign }
        if number == 1 { return sign == 1 }
        if number % 4 == 3, mod8 % 4 == 3 { sign = -sign }
        // from here on both numbers are small
        var (top, bottom) = (Int(prime % BigUInt(number)), number)
        while top != 0 {
            while top.isMultiple(of: 2) {
                top /= 2
                if bottom % 8 == 3 || bottom % 8 == 5 { sign = -sign }
            }
            swap(&top, &bottom)
            if top % 4 == 3, bottom % 4 == 3 { sign = -sign }
            top %= bottom
        }
        return bottom == 1 && sign == 1
    }
}

/// The secret keys of one seat for one hand.
struct SeatKeys: Sendable {
    let main: ShamirRivestAdleman
    let individual: [ShamirRivestAdleman]
    let salts: [Data]

    static func generate(for key: PublicKey) throws -> SeatKeys {
        try SeatKeys(
            main: .generate(for: key),
            individual: concurrentMap(0..<Tile.count) { _ in try .generate(for: key) },
            salts: (0..<Tile.count).map { _ in Data((0..<12).map { _ in UInt8.random(in: .min ... .max) }) })
    }

    /// - Parameter order: replaces the random order in tests.
    func shuffle(_ deck: [Packed], order: [Int]? = nil) -> [Packed] {
        let order = order ?? deck.indices.shuffled()
        return concurrentMap(order) { Packed(main.encryptionKey.encrypt(deck[$0].value)) }
    }

    func lock(_ deck: [Packed]) -> [Packed] {
        concurrentMap(deck.indices) {
            Packed(individual[$0].encryptionKey.encrypt(main.decryptionKey.decrypt(deck[$0].value)))
        }
    }

    func key(at position: Int) -> TileKey {
        TileKey(exponent: Packed(individual[position].decryptionKey.d), salt: salts[position])
    }

    func share(_ position: Int) -> KeyShare { KeyShare(position: position, key: key(at: position)) }

    var allKeys: [TileKey] { (0..<Tile.count).map(key) }

    var fingerprints: [Data] { allKeys.enumerated().map { $1.fingerprint(at: $0) } }
}

extension SeatKeys: Codable {
    private enum CodingKeys: CodingKey { case publicKey, main, individual, salts }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let key = try container.decode(PublicKey.self, forKey: .publicKey)
        func pair(_ exponent: Packed) throws -> ShamirRivestAdleman {
            try ShamirRivestAdleman(publicKey: key, e: exponent.value)
        }
        main = try pair(container.decode(Packed.self, forKey: .main))
        individual = try container.decode([Packed].self, forKey: .individual).map(pair)
        salts = try container.decode([Data].self, forKey: .salts)
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(main.publicKey, forKey: .publicKey)
        try container.encode(Packed(main.encryptionKey.e), forKey: .main)
        try container.encode(individual.map { Packed($0.encryptionKey.e) }, forKey: .individual)
        try container.encode(salts, forKey: .salts)
    }
}
