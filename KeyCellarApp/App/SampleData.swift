#if DEBUG
import KeyCellarCore
import Foundation
import GRDB

/// Debug › Seed Sample Data: thirty fake items across every kind, with
/// projects, tags, expiries and one rotated key, for walking the UI without
/// typing real secrets in. Debug builds only.
enum SampleData {
    static func seed(services: AppServices) async {
        let database = services.database
        let vault = services.vault
        let projects = services.projects
        let names = ["Northwind Studio", "Contoso Group", "Fabrikam", "Tailspin Toys", "Litware"]
        let projectIds = names.compactMap { try? projects.findOrCreate(name: $0).id }
        let services = ["Resend", "GitHub", "AWS", "Stripe", "Slack", "OpenAI", "Cloudflare", "Vercel"]
        let envs: [DeploymentEnvironment?] = [.prod, .staging, .dev, nil]

        for i in 0..<30 {
            let kind = SecretKind.allCases[i % SecretKind.allCases.count]
            let service = services[i % services.count]
            var item = SecretItem(
                kind: kind,
                title: "\(service) – sample \(i + 1)",
                projectId: projectIds[i % projectIds.count],
                service: kind == .apiKey ? service : nil,
                environment: envs[i % envs.count],
                url: kind == .login || kind == .apiKey ? "https://\(service.lowercased()).com" : nil,
                username: kind == .login || kind == .sshKey ? "user\(i)" : nil,
                favorite: i % 7 == 0,
                expiresAt: i % 4 == 0 ? Date().addingTimeInterval([-3, 1, 6, 14, 30, 37, 61, 78][i / 4] * 86_400) : (i % 4 == 1 ? Date().addingTimeInterval(120 * 86_400) : nil)
            )
            if kind == .sshKey { item.metadata = ["host": "10.0.0.\(i)", "publicKey": "ssh-ed25519 AAAAC3Nz…sample\(i)"] }
            var secrets: [String: SecretBytes] = [:]
            switch kind {
            case .apiKey: secrets["key"] = SecretBytes("sample-key-\(i)-not-real")
            case .login: secrets["password"] = SecretBytes("SamplePass\(i)!")
            case .sshKey:
                secrets["privateKey"] = SecretBytes("-----BEGIN OPENSSH PRIVATE KEY-----\nsample\(i)\n-----END OPENSSH PRIVATE KEY-----")
                secrets["passphrase"] = SecretBytes("phrase\(i)")
            case .envSet:
                secrets["env.DATABASE_URL"] = SecretBytes("postgres://u:p@localhost/db\(i)")
                secrets["env.RESEND_API_KEY"] = SecretBytes("re_sample_\(i)")
                secrets["env.PORT"] = SecretBytes("300\(i % 10)")
            case .secureNote: secrets["body"] = SecretBytes("Sample note \(i):\nnothing secret in here")
            case .recoveryCodes:
                secrets["codes"] = SecretBytes((1...10).map { String(format: "%04d-%04d", i, $0) }.joined(separator: "\n"))
                item.recoveryCodeCount = 10
                item.usedRecoveryCodes = [2: Date(), 5: Date()]
            }
            if i % 3 == 0 { secrets["notes"] = SecretBytes("Created from the dashboard on day \(i).") }
            try? await vault.create(item, tags: [["prod", "email", "ci", "infra"][i % 4]], secrets: secrets)
            if i == 24 {
                try? await vault.rotate(itemId: item.id, field: "key", newValue: SecretBytes("sample-key-24-rotated"))
                try? await vault.rotate(itemId: item.id, field: "key", newValue: SecretBytes("sample-key-24-rotated-again"))
                let itemId = item.id
                // Spread over months, for the rotation bar.
                try? await database.dbQueue.write { db in
                    for (slot, days) in [(2, 180), (1, 110), (0, 29)] {
                        try db.execute(sql: "UPDATE secret_blobs SET created_at = ? WHERE item_id = ? AND field = 'key' AND slot = ?",
                                       arguments: [Date().addingTimeInterval(-86_400 * Double(days)), itemId, slot])
                    }
                }
            }
        }
    }
}
#endif
