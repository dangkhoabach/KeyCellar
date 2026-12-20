import AppKit
import KeyCellarCore
import Foundation
import LocalAuthentication
import Testing
@testable import KeyCellar

@MainActor
@Suite struct VaultSessionTests {
    @Test func unlockAndLockDriveTheStateAndTheClipboard() async throws {
        let vault = SecretVault(database: try AppDatabase.inMemory(), sealer: SoftwareSealer())
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("dkb-secret-session-\(UUID().uuidString)"))
        let clipboard = ClipboardService(pasteboard: pasteboard)
        let session = VaultSession(vault: vault, clipboard: clipboard)
        #expect(session.isLocked)

        await session.unlock()
        #expect(!session.isLocked)
        #expect(session.lastUnlockError == nil)

        clipboard.copy(SecretBytes("x"))
        session.lock()
        #expect(session.isLocked)
        #expect(pasteboard.string(forType: .string) == nil, "locking clears our secret from the clipboard")
    }

    @Test func aFailedUnlockStaysLockedAndReportsWhy() async throws {
        struct Refusing: SecretSealing {
            struct Denied: LocalizedError { var errorDescription: String? { "denied" } }
            let inner = SoftwareSealer()
            func seal(_ p: Data, info: Data) throws -> SealedSecret { try inner.seal(p, info: info) }
            func open(_ s: SealedSecret, info: Data) throws -> Data { try inner.open(s, info: info) }
            func beginAuthenticationSession() throws { throw Denied() }
            func endAuthenticationSession() {}
        }
        let vault = SecretVault(database: try AppDatabase.inMemory(), sealer: Refusing())
        let session = VaultSession(vault: vault, clipboard: ClipboardService(pasteboard: NSPasteboard(name: NSPasteboard.Name("x-\(UUID())"))))
        await session.unlock()
        #expect(session.isLocked)
        #expect(session.lastUnlockError == "denied")
    }

    @Test func aCancelledUnlockStaysLockedWithoutAnErrorMessage() async throws {
        struct Cancelling: SecretSealing {
            let inner = SoftwareSealer()
            func seal(_ p: Data, info: Data) throws -> SealedSecret { try inner.seal(p, info: info) }
            func open(_ s: SealedSecret, info: Data) throws -> Data { try inner.open(s, info: info) }
            func beginAuthenticationSession() throws { throw LAError(.userCancel) }
            func endAuthenticationSession() {}
        }
        let vault = SecretVault(database: try AppDatabase.inMemory(), sealer: Cancelling())
        let session = VaultSession(vault: vault, clipboard: ClipboardService(pasteboard: NSPasteboard(name: NSPasteboard.Name("x-\(UUID())"))))
        await session.unlock()
        #expect(session.isLocked)
        #expect(session.lastUnlockError == nil, "dismissing Touch ID is not an error")
    }

    @Test func anUnlockWithOnlyTouchIDCountsAsActivityForTheAutoLock() async throws {
        let vault = SecretVault(database: try AppDatabase.inMemory(), sealer: SoftwareSealer())
        let session = VaultSession(vault: vault, clipboard: ClipboardService(pasteboard: NSPasteboard(name: NSPasteboard.Name("x-\(UUID())"))))
        let monitor = IdleMonitor(policy: { AutoLockPolicy(idleTimeout: .fiveMinutes) },
                                  unlockedSince: { session.unlockedSince },
                                  onLock: { session.lock() })
        #expect(session.unlockedSince == nil)
        await session.unlock()
        let unlockedAt = try #require(session.unlockedSince)

        // Away from the keyboard for 10 minutes, back with only a finger on
        // the sensor: the next poll must not lock again at once.
        let now = unlockedAt.addingTimeInterval(10)
        #expect(monitor.idleSeconds(sinceInput: 600, now: now) == 10)
        monitor.handle(.idle(seconds: monitor.idleSeconds(sinceInput: 600, now: now)))
        #expect(!session.isLocked)

        // Five minutes on from the unlock without input, it locks as before.
        let later = unlockedAt.addingTimeInterval(301)
        monitor.handle(.idle(seconds: monitor.idleSeconds(sinceInput: 900, now: later)))
        #expect(session.isLocked)
        #expect(session.unlockedSince == nil)
        #expect(monitor.idleSeconds(sinceInput: 42, now: later) == 42, "while locked only the input counts")
    }
}
