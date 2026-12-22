import CryptoKit
import Foundation

/// The teeth of the key drawn for an item, so each one is recognised by its
/// shape. Cut from the item's id and nothing else: an id is random and says
/// nothing about the item, while a shape made from a secret, a title or
/// anything derived from them would show a trace of it on screen.
public struct KeyCut: Equatable, Hashable, Sendable {
    public static let toothCount = 7
    public static let depthCount = 4

    /// One depth per tooth, from the ring to the tip: 0 (shallow) to 3 (deep).
    public let depths: [Int]

    /// SHA-256 rather than `Hasher`, which gives another result at every launch.
    /// Neighbours of one depth join into a flat edge, so a cut with too few
    /// steps, a key with hardly any teeth, is left for the next bytes.
    public init(itemId: String) {
        let hash = Array(SHA256.hash(data: Data(itemId.utf8)))
        let cuts = stride(from: 0, through: hash.count - Self.toothCount, by: Self.toothCount).map { start in
            hash[start..<start + Self.toothCount].map { Int($0) % Self.depthCount }
        }
        depths = cuts.first { Self.steps($0) >= Self.minSteps } ?? cuts.max { Self.steps($0) < Self.steps($1) }!
    }

    static let minSteps = 3

    static func steps(_ depths: [Int]) -> Int { zip(depths, depths.dropFirst()).count(where: { $0 != $1 }) }
}
