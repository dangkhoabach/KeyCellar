import AppKit
import KeyCellarCore
import Foundation
import SwiftUI
import Testing
@testable import KeyCellar

@MainActor
@Suite struct RotationTests {
    private func waitUntil(_ condition: @MainActor () -> Bool) async {
        for _ in 0..<100 where !condition() { try? await Task.sleep(for: .milliseconds(20)) }
    }

    @Test func formPresetFollowsTheKindsDefaultLifetime() throws {
        let database = try AppDatabase.inMemory()
        let vault = SecretVault(database: database, sealer: SoftwareSealer())
        var policy = ExpiryPolicy()
        policy.ttlDays[.login] = 30
        let make = { (kind: SecretKind?) in
            ItemFormModel(mode: .create(kind: kind), vault: vault, items: ItemRepository(dbQueue: database.dbQueue),
                          projects: ProjectRepository(dbQueue: database.dbQueue), expiryPolicy: policy)
        }
        #expect(make(.apiKey).expiryPreset == .days90)
        #expect(make(.login).expiryPreset == .days30)
        #expect(make(.secureNote).expiryPreset == .none)
        let picked = make(nil)
        picked.applyDefaultExpiry(.sshKey)
        #expect(picked.expiryPreset == .days365)
    }

    @Test func rotateKeepsHistoryAndResetsExpiryAndMarkRotatedOnlyMovesExpiry() async throws {
        let database = try AppDatabase.inMemory()
        let vault = SecretVault(database: database, sealer: SoftwareSealer())
        let items = ItemRepository(dbQueue: database.dbQueue)
        let actions = ItemActions(vault: vault, items: items, projects: ProjectRepository(dbQueue: database.dbQueue),
                                  clipboard: ClipboardService(pasteboard: NSPasteboard(name: .init("rot-\(UUID())"))),
                                  navigation: AppNavigationState.shared, expiryPolicy: { ExpiryPolicy() })
        let item = SecretItem(kind: .apiKey, title: "k", expiresAt: Date())
        try await vault.create(item, secrets: ["key": SecretBytes("old")])

        actions.rotate(item, field: "key", newValue: "new")
        await waitUntil { (try? items.blobs(for: item.id).count) == 2 }
        #expect(try await vault.reveal(itemId: item.id, field: "key").string == "new")
        #expect(try await vault.reveal(itemId: item.id, field: "key", slot: 1).string == "old")
        let rotated = try #require(try items.fetch(id: item.id))
        let days = Calendar.current.dateComponents([.day], from: .now, to: try #require(rotated.expiresAt)).day ?? 0
        #expect(days >= 89)

        try await vault.setExpiry(itemId: item.id, to: Date())
        actions.markRotated(item)
        await waitUntil { ((try? items.fetch(id: item.id)?.expiresAt)?.flatMap { $0 } ?? Date()) > Date().addingTimeInterval(80 * 86_400) }
        #expect(try items.blobs(for: item.id).count == 2, "no new history entry")
        #expect(actions.lastError == nil)

        // The Rotation page's button: the sheet, or the form for a kind with
        // no single secret to rotate.
        actions.beginRotate(item)
        #expect(actions.rotating?.item.id == item.id)
        #expect(actions.rotating?.field.key == "key")
        actions.rotating = nil
        for kind in [SecretKind.envSet, .recoveryCodes] {
            actions.form = nil
            actions.beginRotate(SecretItem(kind: kind, title: "set"))
            #expect(actions.form != nil && actions.rotating == nil)
        }
    }

    @Test func theSidebarCountsWhatIsDueAndTheDetailKnowsWhenEachVersionWasPutIn() async throws {
        let database = try AppDatabase.inMemory()
        let vault = SecretVault(database: database, sealer: SoftwareSealer())
        for (title, days) in [("past", -3), ("week", 6), ("month", 30)] {
            try await vault.create(SecretItem(kind: .apiKey, title: title, expiresAt: Date().addingTimeInterval(Double(days) * 86_400)),
                                   secrets: ["key": SecretBytes("a")])
        }
        let item = SecretItem(kind: .apiKey, title: "undated")
        try await vault.create(item, secrets: ["key": SecretBytes("a"), "notes": SecretBytes("n")])
        try await vault.rotate(itemId: item.id, field: "key", newValue: SecretBytes("b"))

        let sidebar = SidebarViewModel(database: database, projects: ProjectRepository(dbQueue: database.dbQueue), tags: TagRepository(dbQueue: database.dbQueue))
        sidebar.start()
        await waitUntil { sidebar.counts.all == 4 }
        #expect(sidebar.counts.due == 2, "the one past its date and the one this week")

        let detail = ItemDetailViewModel(vault: vault, dbQueue: database.dbQueue)
        detail.show(itemId: item.id)
        await waitUntil { detail.item != nil }
        #expect(detail.versionDates.mapValues(\.count) == ["key": 2, "notes": 1])
    }

    /// The first reminder comes 14 days ahead, before an item counts as due.
    @Test func aReminderScrollsToItsItemEvenWithASearchLeftInTheField() async throws {
        let database = try AppDatabase.inMemory()
        let vault = SecretVault(database: database, sealer: SoftwareSealer())
        let items = ItemRepository(dbQueue: database.dbQueue)
        let navigation = AppNavigationState.shared
        let actions = ItemActions(vault: vault, items: items, projects: ProjectRepository(dbQueue: database.dbQueue),
                                  clipboard: ClipboardService(pasteboard: NSPasteboard(name: .init("rem-\(UUID())"))), navigation: navigation)
        for index in 0..<20 {
            try await vault.create(SecretItem(kind: .apiKey, title: "past \(index)", expiresAt: Date().addingTimeInterval(-86_400 * Double(index + 1))), secrets: [:])
            try await vault.create(SecretItem(kind: .apiKey, title: "undated \(index)"), secrets: [:])
        }
        let soon = SecretItem(kind: .apiKey, title: "soon", expiresAt: Date().addingTimeInterval(86_400 * 14))
        try await vault.create(soon, secrets: [:])

        navigation.selectedItemIds = []
        defer { navigation.selectedItemIds = [] }
        let model = ItemListViewModel(repository: items, dbQueue: database.dbQueue)
        model.search = "past"
        let host = NSHostingView(rootView: RotationView(model: model, dueCount: 20, navigation: navigation, actions: actions).frame(width: 800, height: 500))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 500), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        await waitUntil { model.items.count == 20 }
        let scroll = try #require(host.firstDescendant(NSScrollView.self))
        #expect(scroll.documentVisibleRect.minY < 1)

        navigation.show(itemId: soon.id)
        await waitUntil { model.items.count == 41 && scroll.documentVisibleRect.minY > 0 }
        #expect(model.search.isEmpty)
        // Twenty rows of 60 above it, as many below: near the middle.
        let page = try #require(scroll.documentView).frame.height
        #expect(abs(scroll.documentVisibleRect.midY / page - 0.5) < 0.1)
        window.close()
    }
}

private extension NSView {
    func firstDescendant<V: NSView>(_ type: V.Type) -> V? {
        for view in subviews {
            if let found = view as? V ?? view.firstDescendant(type) { return found }
        }
        return nil
    }
}
