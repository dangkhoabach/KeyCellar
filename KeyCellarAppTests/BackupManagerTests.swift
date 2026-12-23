import Foundation
import KeyCellarCore
import Testing
@testable import KeyCellar

@Suite struct BackupManagerTests {
    @Test func prunesOnlyOurOldestFiles() {
        let names = [
            "DKB Secret Backup 2026-09-01 10-00.dkbsecret",
            "DKB Secret Backup 2026-09-03 10-00.dkbsecret",
            "DKB Secret Backup 2026-09-02 10-00.dkbsecret",
            "holiday.jpg",
            "DKB Secret Backup 2026-09-04 10-00.dkbsecret",
            "my-own-export.dkbsecret",
        ]
        #expect(BackupManager.filesToPrune(names, keep: 2) == [
            "DKB Secret Backup 2026-09-01 10-00.dkbsecret",
            "DKB Secret Backup 2026-09-02 10-00.dkbsecret",
        ])
        #expect(BackupManager.filesToPrune(names, keep: 10).isEmpty)
    }

    @Test func fileNamesSortChronologically() {
        let a = BackupManager.fileName(for: .init(timeIntervalSince1970: 1_700_000_000))
        let b = BackupManager.fileName(for: .init(timeIntervalSince1970: 1_700_090_000))
        #expect(a < b)
        #expect(a.hasSuffix(".dkbsecret"))
    }

    /// The Backup page shows a spinner for as long as this is set.
    @MainActor
    @Test(arguments: ["correct horse battery", "not the passphrase"])
    func importIsWorkingUntilItEnds(passphrase: String) async throws {
        let source = SecretVault(database: try AppDatabase.inMemory(), sealer: SoftwareSealer())
        try await source.create(SecretItem(kind: .login, title: "Router"), secrets: ["password": SecretBytes("hunter2")])
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).dkbsecret")
        try await VaultBackup.export(vault: source, passphrase: "correct horse battery").write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        let database = try AppDatabase.inMemory()
        let backup = BackupManager(vault: SecretVault(database: database, sealer: SoftwareSealer()), settings: SettingsRepository(dbQueue: database.dbQueue))
        #expect(!backup.isWorking)
        let running = Task { await backup.importFile(url, passphrase: passphrase, mode: .merge) }
        for _ in 0..<1000 where !backup.isWorking { await Task.yield() }
        #expect(backup.isWorking)
        #expect(backup.lastMessage == nil && backup.lastError == nil)
        await running.value
        #expect(!backup.isWorking)
        #expect((backup.lastError == nil) == (passphrase == "correct horse battery"))
    }

    @Test func passphraseStrengthGrowsWithLengthAndVariety() {
        #expect(PassphraseSheet.entropyBits("") == 0)
        #expect(PassphraseSheet.entropyBits("aaaaaaaaaaaa") < PassphraseSheet.entropyBits("aAaAaAaAaAaA"))
        #expect(PassphraseSheet.entropyBits("aAaAaAaAaAaA") < PassphraseSheet.entropyBits("aA1!aA1!aA1!aA1!"))
        // Twelve lowercase letters pass the length rule but not the strength floor.
        #expect(PassphraseSheet.entropyBits("aaaaaaaaaaaa") < PassphraseSheet.minimumBits)
        #expect(PassphraseSheet.entropyBits("correct horse battery staple") >= PassphraseSheet.minimumBits)
    }
}
