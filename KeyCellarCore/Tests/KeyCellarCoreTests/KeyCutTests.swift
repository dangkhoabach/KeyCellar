import Foundation
import Testing
@testable import KeyCellarCore

@Suite struct KeyCutTests {
    @Test func theSameIdAlwaysGivesTheSameKey() {
        let id = "3F2504E0-4F89-41D3-9A0C-0305E82C3301"
        #expect(KeyCut(itemId: id) == KeyCut(itemId: id))
        // Written down: another result here means every item's key changed
        // its shape with an update.
        #expect(KeyCut(itemId: id).depths == [1, 2, 1, 0, 1, 1, 2])
        #expect(KeyCut(itemId: id).depths.count == KeyCut.toothCount)
    }

    @Test func changingTheSecretOrTheNameKeepsTheKey() async throws {
        let t = try TestVault()
        let item = makeItem("Stripe")
        try await t.vault.create(item, secrets: ["key": SecretBytes("first")])
        let before = KeyCut(itemId: try #require(try t.items.fetch(id: item.id)).id)

        try await t.vault.rotate(itemId: item.id, field: "key", newValue: SecretBytes("second"))
        try await t.vault.setSecret(itemId: item.id, field: "key", value: SecretBytes("third"))
        var renamed = try #require(try t.items.fetch(id: item.id))
        renamed.title = "Another name"
        try await t.vault.updateMetadata(renamed, tags: ["new"])
        #expect(KeyCut(itemId: try #require(try t.items.fetch(id: item.id)).id) == before)
    }

    @Test func sameNameAndSecretStillGiveDifferentKeys() {
        // 200 random ids among 4^7 shapes: a few may match, most must not.
        let cuts = Set((0..<200).map { _ in KeyCut(itemId: makeItem("same").id) })
        #expect(cuts.count > 180)
    }

    @Test func noKeyIsLeftWithHardlyAnyTeeth() {
        let cuts = (0..<20_000).map { KeyCut(itemId: "item-\($0)") }
        #expect(cuts.allSatisfy { KeyCut.steps($0.depths) >= KeyCut.minSteps })
        #expect(cuts.allSatisfy { $0.depths.count == KeyCut.toothCount && $0.depths.allSatisfy((0..<KeyCut.depthCount).contains) })
    }
}
