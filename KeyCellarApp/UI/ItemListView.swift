import KeyCellarCore
import SwiftUI

struct ItemListView: View {
    @Bindable var navigation: AppNavigationState
    let model: ItemListViewModel
    let projects: [Project]
    let actions: ItemActions
    @State private var isNarrow = false

    var body: some View {
        Group {
            if model.items.isEmpty {
                emptyState.opacity(model.isAwaitingItems ? 0 : 1)
            } else {
                List(model.items, selection: $navigation.selectedItemIds) { item in
                    let selected = navigation.selectedItemIds.contains(item.id)
                    ItemRowView(item: item, projectName: projects.first { $0.id == item.projectId }?.name,
                                isSelected: selected, showsLastUse: navigation.sidebarSelection == .section(.recent),
                                showsRing: !isNarrow)
                        .tag(item.id)
                        .draggable(item.id)
                        .contextMenu { contextMenu(for: item) }
                        .listRowSeparator(.hidden)
                        .listRowBackground(RowSelection(isSelected: selected))
                        .background(PlainTableSelection())
                }
                .scrollContentBackground(.hidden)
                .onDeleteCommand { actions.trashOrPurgeSelection() }
                .onCopyCommand { actions.copyPrimaryOfSelection(); return [] }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onGeometryChange(for: Bool.self) { $0.size.width < 330 } action: { isNarrow = $0 }
        .onAppear { model.show(navigation.sidebarSelection) }
        // The selection is cleared by the sidebar itself on a user click, not
        // here: this also fires after `AppNavigationState.show(itemId:)`
        // switched the sidebar, and wiped the item it had just selected.
        .onChange(of: navigation.sidebarSelection) { _, selection in model.show(selection) }
    }

    private var emptyState: some View {
        Group {
            if !model.search.isEmpty {
                ContentUnavailableView.search(text: model.search)
            } else if navigation.sidebarSelection.isTrash {
                ContentUnavailableView("Trash Is Empty", systemImage: "trash")
            } else {
                ContentUnavailableView {
                    Label("No Items", systemImage: "key")
                } description: {
                    Text("Press ⌘N to add one, ⌘⇧N to create one from the clipboard, or drop a .env file here.")
                }
            }
        }
        .frame(maxHeight: .infinity)
    }

    @ViewBuilder
    private func contextMenu(for item: SecretItem) -> some View {
        if navigation.sidebarSelection.isTrash {
            Button("Restore") { actions.restore(item) }
            Button("Delete Permanently", role: .destructive) { actions.requestPurge(item) }
        } else {
            if item.kind == .recoveryCodes {
                Button("Copy Next Unused Code") { actions.copyPrimary(item) }
            } else if item.kind.template.primaryField != nil {
                Button("Copy \(Text(LocalizedStringKey(primaryLabel(item))))") { actions.copyPrimary(item) }
            }
            Button(item.favorite ? "Remove from Favorites" : "Add to Favorites") { actions.toggleFavorite(item) }
            Button("Edit…") { actions.edit(item) }
            Divider()
            Button("Move to Trash", role: .destructive) { actions.trash(item) }
        }
    }

    private func primaryLabel(_ item: SecretItem) -> String {
        item.kind.template.primaryField?.label ?? "Secret"
    }
}

/// Sort and environment, next to the search in the toolbar.
struct ItemListFilterMenu: View {
    @Bindable var model: ItemListViewModel

    var body: some View {
        Menu {
            Picker("Sort", selection: $model.sort) {
                Text("Title").tag(ItemQuery.Sort.title)
                Text("Last Used").tag(ItemQuery.Sort.lastUsed)
                Text("Created").tag(ItemQuery.Sort.created)
                Text("Expires").tag(ItemQuery.Sort.expires)
            }
            .pickerStyle(.inline)
            Divider()
            Picker("Environment", selection: $model.environmentFilter) {
                Text("Any Environment").tag(DeploymentEnvironment?.none)
                ForEach(DeploymentEnvironment.allCases, id: \.self) { env in
                    Text(env.title).tag(DeploymentEnvironment?.some(env))
                }
            }
            .pickerStyle(.inline)
        } label: {
            Label("Sort and Filter", systemImage: model.environmentFilter == nil ? "line.3.horizontal.decrease" : "line.3.horizontal.decrease.circle.fill")
        }
        .menuIndicator(.hidden)
        .help("Sort and Filter")
    }
}

extension Notification.Name {
    /// Posted by the ⌘F command; the toolbar's search field takes the focus.
    static let focusSearch = Notification.Name("KeyCellar.focusSearch")
}
