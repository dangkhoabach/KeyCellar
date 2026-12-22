import KeyCellarCore
import SwiftUI

/// Sidebar, then the page it selects: the item list with its detail, the
/// Rotation page across the whole width, or Settings.
struct ContentView: View {
    @Bindable private var navigation = AppNavigationState.shared
    @State private var sidebar: SidebarViewModel
    @State private var list: ItemListViewModel
    /// The Rotation page's items: all of them, with a search of its own.
    @State private var rotation: ItemListViewModel
    @State private var detail: ItemDetailViewModel
    @Bindable private var actions: ItemActions
    private let clipboard: ClipboardService
    private let session: VaultSession
    private let preferences: AppPreferences
    private let backup: BackupManager
    private let idleMonitor: IdleMonitor
    @State private var settingsSection: SettingsSection = .general

    init(services: AppServices = .shared) {
        _sidebar = State(initialValue: SidebarViewModel(database: services.database, projects: services.projects, tags: services.tags))
        _list = State(initialValue: ItemListViewModel(repository: services.items, dbQueue: services.database.dbQueue))
        _rotation = State(initialValue: ItemListViewModel(repository: services.items, dbQueue: services.database.dbQueue))
        let preferences = services.preferences
        _detail = State(initialValue: ItemDetailViewModel(vault: services.vault, dbQueue: services.database.dbQueue, revealSeconds: { preferences.revealSeconds }))
        actions = services.actions
        clipboard = services.clipboard
        session = services.session
        self.preferences = preferences
        backup = services.backup
        idleMonitor = services.idleMonitor
    }

    var body: some View {
        Group {
            if session.isLocked {
                // Replaced, not overlaid: nothing of the vault is in the view
                // hierarchy while locked.
                LockScreenView(session: session)
            } else {
                splitView
            }
        }
        .frame(minWidth: 900, minHeight: 560)
        .tint(Palette.accent)
        .onChange(of: session.isLocked) { _, locked in
            if locked {
                detail.hideAll()
                actions.form = nil
                AppServices.shared.quickSearch.dismiss()
            }
        }
    }

    private var splitView: some View {
        NavigationSplitView {
            SidebarView(navigation: navigation, model: sidebar).staysBelowToolbar(Palette.sidebar)
        } detail: {
            page
                // On the detail column, not the whole split view: the
                // sidebar runs the window's full height, and a bar across
                // the bottom would cover its pinned Settings row.
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    StatusBarView(preferences: preferences, clipboard: clipboard, backup: backup, idleMonitor: idleMonitor)
                }
                .background(Palette.window.ignoresSafeArea())
                .toolbar { toolbar }
        }
        .onChange(of: navigation.selectedItemId, initial: true) { _, id in detail.show(itemId: id) }
        .sheet(item: $actions.form) { form in
            ItemFormView(model: form) { actions.form = nil }.environment(\.locale, AppLocale.selected.locale)
        }
        .sheet(isPresented: Binding(get: { actions.rotating != nil }, set: { if !$0 { actions.rotating = nil } })) {
            if let rotating = actions.rotating {
                RotateSheet(item: rotating.item, field: rotating.field, ttlDays: preferences.expiry.ttl(for: rotating.item.kind)) { value in
                    actions.rotate(rotating.item, field: rotating.field.key, newValue: value)
                    actions.rotating = nil
                } onCancel: { actions.rotating = nil }
                .environment(\.locale, AppLocale.selected.locale)
            }
        }
        .overlay(alignment: .bottom) { CopyToast(clipboard: clipboard) }
        .confirmationDialog(purgeTitle, isPresented: Binding(get: { !actions.pendingPurge.isEmpty }, set: { if !$0 { actions.pendingPurge = [] } })) {
            Button("Delete Permanently", role: .destructive) { actions.confirmPendingPurge() }
        } message: {
            Text("Secrets and history cannot be recovered.")
        }
        .alert("Something went wrong", isPresented: Binding(get: { actions.lastError != nil }, set: { if !$0 { actions.lastError = nil } })) {
            Button("OK") {}
        } message: {
            Text(actions.lastError ?? "")
        }
        .dropDestination(for: URL.self) { urls, _ in
            if let url = urls.first(where: { $0.lastPathComponent.hasPrefix(".env") || $0.pathExtension == "env" }) {
                actions.newEnvSet(fromFile: url)
                return true
            }
            if let url = urls.first(where: { $0.pathExtension.lowercased() == "txt" }) {
                return actions.newRecoveryCodes(fromFile: url)
            }
            return false
        }
    }

    @ViewBuilder
    private var page: some View {
        switch navigation.sidebarSelection {
        case .section(.settings):
            ListDetailSplit {
                SettingsSectionList(selection: $settingsSection)
            } detail: {
                SettingsView(section: settingsSection, preferences: preferences, backup: backup)
            }
        case .section(.rotation):
            RotationView(model: rotation, dueCount: sidebar.counts.due, navigation: navigation, actions: actions)
                .staysBelowToolbar()
        default:
            ListDetailSplit {
                ItemListView(navigation: navigation, model: list, projects: sidebar.projects, actions: actions)
            } detail: {
                ItemDetailView(model: detail, actions: actions, clipboard: clipboard, inTrash: navigation.sidebarSelection.isTrash)
            }
        }
    }

    /// Search over the list it filters, the selected item's actions and the
    /// main button at the trailing edge. Liquid Glass on macOS 26 and later.
    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        let selection = navigation.sidebarSelection
        if !selection.isSettings {
            ToolbarItem(placement: .navigation) {
                searchField(selection.isRotation ? rotation : list)
            }
            if !selection.isRotation {
                ToolbarItem(placement: .navigation) { ItemListFilterMenu(model: list) }
            }
            // `Spacer` becomes NSToolbar's flexible space, which is what
            // pushes the buttons to the right edge.
            ToolbarItem(placement: .primaryAction) { Spacer() }
            if !selection.isRotation, !selection.isTrash, let item = detail.item {
                ToolbarItemGroup(placement: .primaryAction) {
                    Button(item.favorite ? "Unfavorite" : "Favorite", systemImage: item.favorite ? "star.fill" : "star") {
                        actions.toggleFavorite(item)
                    }
                    .foregroundStyle(item.favorite ? Palette.accent : Palette.text)
                    .help(item.favorite ? "Unfavorite" : "Favorite")
                    Button("Edit", systemImage: "pencil") { actions.edit(item) }.help("Edit")
                    Button("Move to Trash", systemImage: "trash") { actions.trash(item) }.help("Move to Trash")
                }
            }
            if !selection.isTrash {
                ToolbarItem(placement: .primaryAction) { newItemMenu }
                ToolbarItem(placement: .primaryAction) { newItemButton }
            }
        }
    }

    private func searchField(_ model: ItemListViewModel) -> some View {
        @Bindable var model = model
        return NativeSearchField(text: $model.search, placeholder: String(localized: "Search", bundle: AppLocale.bundle))
            .frame(width: 210)
    }
}

extension ContentView {
    /// Adds an item, of the kind the sidebar is showing if any.
    private var newItemButton: some View {
        Button {
            if case .kind(let kind) = navigation.sidebarSelection {
                actions.newItem(kind: kind)
            } else {
                actions.newItem()
            }
        } label: {
            Label("New", systemImage: "plus").labelStyle(.titleAndIcon).fontWeight(.semibold)
        }
        .primaryButton()
        .help("New Item")
    }

    /// Every kind and ⌘⇧N's from-clipboard path. Its own item: a menu in the
    /// toolbar does not take the yellow of the main button.
    private var newItemMenu: some View {
        Menu {
            ForEach(SecretKind.allCases, id: \.self) { kind in
                Button(kind.singularTitle, systemImage: kind.systemImage) { actions.newItem(kind: kind) }
            }
            Divider()
            Button("New Item from Clipboard…") { actions.newItemFromClipboard() }
        } label: {
            Label("New Item of a Kind", systemImage: "ellipsis")
        }
        .menuIndicator(.hidden)
        .help("New Item of a Kind")
    }

    private var purgeTitle: Text {
        actions.pendingPurge.count == 1
            ? Text("Delete “\(actions.pendingPurge[0].title)” permanently?")
            : Text("Delete \(actions.pendingPurge.count) items permanently?")
    }
}

/// The list and the page of what is selected in it. Not an `HSplitView`: that
/// gives the list a new width whenever the page's content changes.
private struct ListDetailSplit<List: View, Detail: View>: View {
    @ViewBuilder let list: List
    @ViewBuilder let detail: Detail
    @AppStorage("listColumnWidth") private var storedWidth = 346.0
    @State private var dragStart: Double?

    private static var minDetail: CGFloat { 400 }
    private static var widths: ClosedRange<Double> { 260...460 }

    var body: some View {
        GeometryReader { proxy in
            HStack(spacing: 0) {
                list.staysBelowToolbar()
                    .frame(width: max(min(storedWidth, proxy.size.width - Self.minDetail), Self.widths.lowerBound))
                Palette.line.frame(width: 1)
                    .ignoresSafeArea()
                    .overlay { handle }
                    .zIndex(1)
                detail.frame(maxWidth: .infinity, maxHeight: .infinity).staysBelowToolbar()
            }
        }
    }

    private var handle: some View {
        Color.clear
            .frame(width: 9)
            .contentShape(Rectangle())
            .onHover { $0 ? NSCursor.resizeLeftRight.push() : NSCursor.pop() }
            .gesture(DragGesture(coordinateSpace: .global)
                .onChanged { drag in
                    let start = dragStart ?? storedWidth
                    dragStart = start
                    storedWidth = min(max(start + drag.translation.width, Self.widths.lowerBound), Self.widths.upperBound)
                }
                .onEnded { _ in dragStart = nil })
    }
}

/// "Copied — clears in 45s", driven by the clipboard's own countdown.
struct CopyToast: View {
    let clipboard: ClipboardService
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // The animation is outside the `if`, or nothing is there to run it
        // when the message comes and goes.
        ZStack {
            if let remaining = clipboard.remainingSeconds {
                Label("Copied — clears in \(remaining)s", systemImage: "doc.on.clipboard")
                    .font(.callout)
                    .monospacedDigit()
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .foregroundStyle(Palette.text)
                    .background(Palette.card, in: Capsule())
                    .overlay(Capsule().strokeBorder(Palette.edge))
                    .padding(.bottom, 16)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.default, value: clipboard.remainingSeconds == nil)
    }
}
