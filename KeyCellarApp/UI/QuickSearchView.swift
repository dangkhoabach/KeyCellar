import KeyCellarCore
import SwiftUI

/// Type → ranked hits → Enter copies the primary secret, ⌘Enter opens the
/// item in the main window. Shared by the menu bar dropdown and the
/// floating `QuickSearchPanel`.
@MainActor
@Observable
final class QuickSearchModel {
    var query = "" { didSet { search() } }
    private(set) var results: [SecretItem] = []
    var selectedIndex = 0

    private let repository: ItemRepository
    let limit: Int

    init(repository: ItemRepository, limit: Int = 8) {
        self.repository = repository
        self.limit = limit
        search()
    }

    func search() {
        let all = (try? repository.fetch(ItemQuery(scope: .all, search: query))) ?? []
        results = QuickSearchRanker.rank(all, query: query, limit: limit)
        selectedIndex = 0
    }

    var selected: SecretItem? {
        results.indices.contains(selectedIndex) ? results[selectedIndex] : nil
    }

    func moveSelection(_ delta: Int) {
        guard !results.isEmpty else { return }
        selectedIndex = (selectedIndex + delta + results.count) % results.count
    }

    func reset() {
        query = ""
    }
}

struct QuickSearchView: View {
    @Bindable var model: QuickSearchModel
    let onCopy: (SecretItem) -> Void
    let onOpen: (SecretItem) -> Void
    let onDismiss: () -> Void
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(Palette.textMuted)
                TextField("Search secrets", text: $model.query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 16))
                    .foregroundStyle(Palette.text)
                    .focused($focused)
                    .onSubmit { if let item = model.selected { onCopy(item) } }
                    .onKeyPress(.downArrow) { model.moveSelection(1); return .handled }
                    .onKeyPress(.upArrow) { model.moveSelection(-1); return .handled }
                    .onKeyPress(.escape) { onDismiss(); return .handled }
                    .onKeyPress(.return, phases: .down) { press in
                        guard press.modifiers.contains(.command), let item = model.selected else { return .ignored }
                        onOpen(item)
                        return .handled
                    }
            }
            .padding(.horizontal, 14)
            .frame(height: 44)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(focused ? Palette.keyFill : Palette.edge))
            if model.results.isEmpty {
                Text(model.query.isEmpty ? "No items yet" : "No matches")
                    .foregroundStyle(Palette.textMuted)
                    .padding(.vertical, 14)
            } else {
                VStack(spacing: 2) {
                    ForEach(Array(model.results.enumerated()), id: \.element.id) { index, item in
                        row(item, selected: index == model.selectedIndex)
                            .contentShape(Rectangle())
                            .onTapGesture { onCopy(item) }
                            .onHover { if $0 { model.selectedIndex = index } }
                    }
                }
            }
            HStack(spacing: 6) {
                KeyCap(symbol: "↩")
                Text("copy").padding(.trailing, 6)
                KeyCap(symbol: "⌘↩")
                Text("open")
                Spacer()
                Text("Touch ID on copy")
            }
            .font(.system(size: 12))
            .foregroundStyle(Palette.textMuted)
            .padding(.horizontal, 4)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .onAppear { focused = true }
    }

    private func row(_ item: SecretItem, selected: Bool) -> some View {
        let detail = [item.service, item.username].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        return HStack(spacing: 11) {
            ItemKey(itemId: item.id, height: 15, color: selected ? Palette.accent : Palette.textMuted)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(Palette.text).help(item.title)
                // On the selected row the environment moves here: its chip and
                // the Touch ID mark together left no room for the name.
                let name = detail.isEmpty ? Text(item.kind.singularTitle) : Text(verbatim: detail)
                Group {
                    if selected, let environment = item.environment { Text("\(name) · \(Text(environment.title))") } else { name }
                }
                .font(.system(size: 12))
                .foregroundStyle(Palette.textMuted)
            }
            .lineLimit(1)
            Spacer(minLength: 4)
            if !selected { item.environment?.chip }
            if selected {
                Image(systemName: "touchid").font(.system(size: 16)).foregroundStyle(Palette.accent)
                    .accessibilityLabel("Copy (Touch ID)")
                KeyCap(symbol: "↩").accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 52)
        .background(selected ? Palette.selection : .clear, in: RoundedRectangle(cornerRadius: 13))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { onCopy(item) }
    }
}
