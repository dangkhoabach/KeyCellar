import KeyCellarCore
import SwiftUI

/// The menu bar panel, laid out as in the author's other menu bar apps: a
/// header, the quick search when the vault is unlocked (or the way to unlock
/// it), and a footer with the app-level actions.
struct MenuBarPanelView: View {
    static let width: CGFloat = 360

    @AppStorage("languagePreference") private var languageRaw = AppLocale.systemDefault.rawValue
    /// Counts the openings: the content is made again for each, so it
    /// unlocks or focuses the search as it appears.
    @State private var opening = 0
    /// The panel is kept after it closes. Made for its first opening, so open.
    @State private var isOpen = true

    var body: some View {
        // The panel is not part of a SwiftUI scene, so the in-app language is
        // applied here rather than inherited.
        MenuBarPanelContent(isOpen: isOpen)
            .id(opening)
            .environment(\.locale, (AppLocale(rawValue: languageRaw) ?? .systemDefault).locale)
            .frame(width: Self.width)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                StatusBarController.shared.fitPanel(height: height)
            }
            .frame(maxHeight: .infinity, alignment: .top)
            .onReceive(NotificationCenter.default.publisher(for: .menuBarPanelOpened)) { _ in
                opening += 1
                isOpen = true
            }
            .onReceive(NotificationCenter.default.publisher(for: .menuBarPanelClosed)) { _ in isOpen = false }
    }
}

private struct MenuBarPanelContent: View {
    let isOpen: Bool
    private let services = AppServices.shared
    @State private var model = QuickSearchModel(repository: AppServices.shared.items, limit: 5)

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(verbatim: "KeyCellar").font(.system(size: 16, weight: .bold)).foregroundStyle(Palette.text)
                Spacer()
                lockState
                    .font(.system(size: 12, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(Palette.textMuted)
            }
            .padding(.horizontal, 18)
            .padding(.top, 14)
            .padding(.bottom, services.session.isLocked ? 10 : 0)
            if services.session.isLocked {
                // Opening the panel while locked asks for Touch ID right
                // away, so a search is one click from the menu bar; the
                // button is the retry.
                HStack {
                    Image(systemName: "lock.fill").foregroundStyle(Palette.textMuted)
                    Text("Vault is locked").foregroundStyle(Palette.text)
                    Spacer()
                    Button("Unlock…", systemImage: "touchid") { unlock() }
                        .primaryButton()
                        .disabled(services.session.isUnlocking)
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 14)
                // Only while the panel is on screen: it is kept after its
                // first opening, and its content follows the vault even when
                // closed, so an auto-lock would bring Touch ID up unasked.
                .onAppear { if StatusBarController.shared.isPanelOpen { unlock() } }
            } else {
                QuickSearchView(model: model,
                                onCopy: { item in
                                    services.actions.copyPrimary(item)
                                    StatusBarController.shared.closePanel()
                                },
                                onOpen: { open($0) },
                                onDismiss: { StatusBarController.shared.closePanel() })
                    .onAppear { model.search() }
            }
            Palette.line.frame(height: 1)
            footer
        }
        .fixedSize(horizontal: false, vertical: true)
        .background(Palette.sidebar)
        .tint(Palette.accent)
    }

    /// Locked, or how long until the vault locks by itself.
    @ViewBuilder
    private var lockState: some View {
        let timeout = services.preferences.autoLock.idleTimeout
        if services.session.isLocked {
            Label("Locked", systemImage: "lock.fill")
        } else if timeout == .never {
            Label("Unlocked", systemImage: "lock.open")
        } else {
            // Not in a closed panel: the clock would redraw it every second.
            if isOpen {
                TimelineView(.periodic(from: .now, by: 1)) { _ in countdown(timeout) }
            } else {
                countdown(timeout)
            }
        }
    }

    private func countdown(_ timeout: AutoLockPolicy.IdleTimeout) -> some View {
        let remaining = max(0, Double(timeout.rawValue) - services.idleMonitor.idleSeconds())
        return Label {
            Text(Duration.seconds(remaining), format: .time(pattern: .minuteSecond))
        } icon: {
            Image(systemName: "lock.open")
        }
        .help("Auto-lock in \(Duration.seconds(remaining).formatted(.time(pattern: .minuteSecond)))")
    }

    private var footer: some View {
        HStack(spacing: 2) {
            footerButton("Show KeyCellar", systemImage: "macwindow") { WindowPresenter.showMainWindow() }
            if !services.session.isLocked {
                footerButton("New Item", systemImage: "plus") {
                    WindowPresenter.showMainWindow()
                    services.actions.newItem()
                }
                footerButton("Lock Now", systemImage: "lock") { services.session.lock() }
            }
            footerButton("Settings…", systemImage: "gearshape") { WindowPresenter.showSettings() }
            Spacer()
            footerButton("Quit KeyCellar", systemImage: "power") { NSApp.terminate(nil) }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private func footerButton(_ title: LocalizedStringKey, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 13))
                .frame(width: 28, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(Palette.textSoft)
        .help(title)
        .accessibilityLabel(title)
    }

    private func unlock() {
        Task {
            await services.session.unlock()
            StatusBarController.shared.regainFocus()
        }
    }

    private func open(_ item: SecretItem) {
        StatusBarController.shared.closePanel()
        WindowPresenter.showMainWindow()
        AppNavigationState.shared.sidebarSelection = .section(.all)
        AppNavigationState.shared.show(itemId: item.id)
    }
}
