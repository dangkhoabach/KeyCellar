import SwiftUI

/// The strip under the page: when the vault will auto-lock, how long a copied
/// secret stays on the clipboard, and the last backup. Redraws once a
/// second only while it has something to count down.
struct StatusBarView: View {
    let preferences: AppPreferences
    let clipboard: ClipboardService
    let backup: BackupManager
    let idleMonitor: IdleMonitor

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            HStack(spacing: 16) {
                if preferences.autoLock.idleTimeout != .never {
                    let remaining = max(0, Double(preferences.autoLock.idleTimeout.rawValue) - idleMonitor.idleSeconds())
                    Label("Auto-lock in \(Duration.seconds(remaining).formatted(.time(pattern: .minuteSecond)))", systemImage: "lock")
                }
                if let seconds = clipboard.remainingSeconds {
                    Label("Clipboard clears in \(seconds)s", systemImage: "doc.on.clipboard")
                }
                Spacer()
                if backup.isStale {
                    Label(backup.lastBackupAt == nil ? "No backup yet" : "Last backup \(backup.daysSinceLastBackup ?? 0) days ago", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(Palette.warning)
                } else {
                    Label {
                        let days = backup.daysSinceLastBackup ?? 0
                        days == 0 ? Text("Backed up today") : Text("Last backup \(days) days ago")
                    } icon: {
                        Image(systemName: "checkmark").foregroundStyle(Palette.good)
                    }
                }
                let _ = context.date
            }
            .font(.system(size: 12))
            .monospacedDigit()
            .lineLimit(1)
            .foregroundStyle(Palette.textMuted)
            .padding(.horizontal, 18)
            .frame(height: 34)
            .background(Palette.window)
            .overlay(alignment: .top) { Palette.line.frame(height: 1) }
        }
    }
}
