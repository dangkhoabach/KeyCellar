import KeyCellarCore
import SwiftUI

struct ItemDetailView: View {
    let model: ItemDetailViewModel
    let actions: ItemActions
    let clipboard: ClipboardService
    let inTrash: Bool
    @State private var confirmEnvExport = false

    var body: some View {
        if let item = model.item {
            ScrollView {
                VStack(spacing: 18) {
                    ItemHero(item: item, model: model, actions: actions, clipboard: clipboard, inTrash: inTrash)
                    if item.expiresAt != nil || primaryVersions(item).count > 1 {
                        RotationCard(item: item, versionDates: primaryVersions(item), actions: actions, inTrash: inTrash)
                    }
                    if item.kind == .recoveryCodes {
                        RecoveryCodesSection(item: item, model: model, actions: actions, inTrash: inTrash)
                    }
                    fieldsCard(item)
                    if item.kind == .envSet, !model.secretFields.isEmpty, !inTrash {
                        Button("Export as .env…", systemImage: "square.and.arrow.up") { confirmEnvExport = true }
                            .secondaryButton()
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    if model.historyCounts.values.contains(where: { $0 > 0 }) {
                        historyCard(item)
                    }
                }
                .padding(.horizontal, 22)
                .padding(.top, 4)
                .padding(.bottom, 22)
            }
            .id(item.id)
            .confirmationDialog("Export as a plain .env file?", isPresented: $confirmEnvExport) {
                Button("Export Unencrypted File") { actions.exportEnvFile(item) }
            } message: {
                Text("The file will contain every value in plain text. Keep it out of version control and delete it when you're done.")
            }
        } else {
            ContentUnavailableView("No Item Selected", systemImage: "key")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func primaryVersions(_ item: SecretItem) -> [Date] {
        // A set of codes is replaced, not rotated: it has no versions.
        guard let primary = item.kind.template.primaryField, item.kind != .recoveryCodes else { return [] }
        return model.versionDates[primary.key] ?? []
    }

    /// The main secret first, then what is stored in the clear, the other
    /// secrets, the tags and the dates.
    private func fieldsCard(_ item: SecretItem) -> some View {
        let template = item.kind.template
        let primary = template.primaryField?.key
        return FieldCard {
            ForEach(model.secretFields.filter { $0 == primary && $0 != "codes" }, id: \.self) { secretRow(item, $0) }
            if model.secretFields.isEmpty {
                FieldRow(label: Text("Secrets"), labelWidth: labelWidth(item)) { Text("No secret values.").foregroundStyle(Palette.textMuted) } actions: {}
            }
            ForEach(template.fields.filter { !$0.isSecret && $0.key != "environment" }, id: \.key) { spec in
                if let value = metadataValue(item, spec.key), !value.isEmpty {
                    metadataRow(spec, value)
                }
            }
            ForEach(model.secretFields.filter { $0 != primary }, id: \.self) { secretRow(item, $0) }
            if !model.tags.isEmpty {
                FieldRow(label: Text("Tags"), labelWidth: labelWidth(item)) {
                    HStack(spacing: 6) {
                        ForEach(model.tags) { Chip(text: Text(verbatim: $0.name), background: Palette.tile) }
                    }
                } actions: {}
            }
            FieldRow(label: Text("Created"), labelWidth: labelWidth(item)) { Text(item.createdAt, format: .dateTime.day().month().year().hour().minute()) } actions: {}
            FieldRow(label: Text("Updated"), labelWidth: labelWidth(item)) { Text(item.updatedAt, format: .dateTime.day().month().year().hour().minute()) } actions: {}
        }
    }

    private func secretRow(_ item: SecretItem, _ field: String) -> some View {
        SecretFieldRow(
            label: fieldLabel(item, field),
            field: field,
            multiline: item.kind.template.fields.first { $0.key == field }?.isMultiline ?? false,
            labelWidth: labelWidth(item),
            model: model,
            onCopy: { actions.copy(item, field: field) },
            onError: { actions.report($0) }
        )
    }

    /// Variable names are longer than the fields of the other kinds.
    private func labelWidth(_ item: SecretItem) -> CGFloat { item.kind == .envSet ? 170 : 110 }

    private func fieldLabel(_ item: SecretItem, _ field: String) -> Text {
        item.kind.template.fields.first { $0.key == field }.map { Text(LocalizedStringKey($0.label)) }
            ?? Text(verbatim: String(field.dropFirst(SecretItem.envFieldPrefix.count)))
    }

    private func metadataRow(_ spec: FieldSpec, _ value: String) -> some View {
        FieldRow(label: Text(LocalizedStringKey(spec.label))) {
            if spec.key == "url", let url = URL(string: value.hasPrefix("http") ? value : "https://\(value)") {
                Link(value, destination: url).foregroundStyle(Palette.accent).underline().lineLimit(1)
            } else {
                Text(value)
                    .textSelection(.enabled)
                    .lineLimit(spec.isMultiline ? nil : 1)
                    .font(spec.isMultiline ? .system(.body, design: .monospaced) : .system(size: 13.5))
            }
        } actions: {
            Button { actions.copyMetadata(value) } label: { Image(systemName: "doc.on.doc") }
                .help("Copy")
                .accessibilityLabel("Copy \(Text(LocalizedStringKey(spec.label)))")
        }
    }

    private func metadataValue(_ item: SecretItem, _ key: String) -> String? {
        switch key {
        case "service": item.service
        case "url": item.url
        case "username": item.username
        default: item.metadata[key]
        }
    }

    private func historyCard(_ item: SecretItem) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("History").font(.system(size: 14, weight: .semibold)).foregroundStyle(Palette.text)
                .accessibilityAddTraits(.isHeader)
            ForEach(model.secretFields.filter { (model.historyCounts[$0] ?? 0) > 0 }, id: \.self) { field in
                DisclosureGroup("\(fieldLabel(item, field)) — \(model.historyCounts[field] ?? 0) previous") {
                    ForEach(1...(model.historyCounts[field] ?? 1), id: \.self) { slot in
                        SecretFieldRow(
                            label: Text("Version -\(slot)"), field: field, slot: slot, model: model,
                            onCopy: { actions.copy(item, field: field, slot: slot) },
                            onError: { actions.report($0) }
                        )
                    }
                }
            }
        }
        .card()
    }
}

/// The top of an item's page: its key, its name and the one thing it is
/// opened for most, copying the secret.
private struct ItemHero: View {
    let item: SecretItem
    let model: ItemDetailViewModel
    let actions: ItemActions
    let clipboard: ClipboardService
    let inTrash: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 26) {
                    key(height: 86)
                    titles
                }
                VStack(alignment: .leading, spacing: 18) {
                    key(height: 60)
                    titles
                }
            }
            if inTrash || primary != nil { buttonRow }
        }
        .card(padding: 26)
    }

    private var buttonRow: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                mainButton
                otherButtons
                Spacer(minLength: 10)
                note
            }
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) { mainButton; otherButtons }
                note
            }
            VStack(alignment: .leading, spacing: 10) {
                mainButton
                HStack(spacing: 10) { otherButtons }
                note
            }
        }
        .controlSize(.extraLarge)
    }

    private func key(height: CGFloat) -> some View {
        ItemKey(itemId: item.id, height: height, color: inTrash ? Palette.textMuted : Palette.keyFill)
    }

    private var titles: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 7) {
                Chip(text: Text(item.kind.singularTitle), color: Palette.accent, background: Palette.selection)
                item.environment?.chip
                if inTrash { Chip(text: Text("In Trash"), color: Palette.danger) }
            }
            Text(item.title)
                .font(.system(size: 25, weight: .bold))
                .foregroundStyle(Palette.text)
                .lineLimit(2)
                .textSelection(.enabled)
                .accessibilityAddTraits(.isHeader)
            subtitle.foregroundStyle(Palette.textMuted).lineLimit(1)
        }
        .frame(minWidth: 180, idealWidth: 220, maxWidth: .infinity, alignment: .leading)
    }

    private var subtitle: Text {
        let used = item.lastUsedAt.map { Text("used \(Text($0, format: .relative(presentation: .named)))") } ?? Text("not used yet")
        guard let name = [item.service, item.username].compactMap({ $0 }).first(where: { !$0.isEmpty }) else { return used }
        return Text("\(Text(verbatim: name)) · \(used)")
    }

    /// The field the main button copies; none for a kind without one.
    private var primary: FieldSpec? {
        item.kind.template.primaryField.flatMap { model.secretFields.contains($0.key) ? $0 : nil }
    }

    @ViewBuilder
    private var mainButton: some View {
        if inTrash {
            Button("Restore", systemImage: "arrow.uturn.backward") { actions.restore(item) }.primaryButton().fixedSize()
        } else if let primary {
            Button { actions.copyPrimary(item) } label: {
                Label {
                    item.kind == .recoveryCodes ? Text("Copy Next Unused") : Text("Copy \(Text(LocalizedStringKey(primary.label)))")
                } icon: {
                    Image(systemName: "touchid")
                }
                .fontWeight(.semibold)
            }
            .primaryButton()
            .disabled(item.kind == .recoveryCodes && item.remainingRecoveryCodes == 0)
            .help("Copy (Touch ID)")
            .fixedSize()
        }
    }

    @ViewBuilder
    private var otherButtons: some View {
        Group {
            if inTrash {
                Button("Delete Permanently", systemImage: "trash.slash") { actions.requestPurge(item) }
            } else if let primary {
                let shown = model.isRevealed(primary.key)
                Button(shown ? "Hide" : "Reveal", systemImage: shown ? "eye.slash" : "eye") {
                    Task {
                        do { try await model.toggleReveal(primary.key) } catch { actions.report(error) }
                    }
                }
                .help(shown ? "Hide" : "Reveal (Touch ID)")
                Button(item.kind == .recoveryCodes ? "Replace Codes…" : "Rotate…", systemImage: "arrow.triangle.2.circlepath") {
                    actions.beginRotate(item)
                }
            }
        }
        .secondaryButton()
        .fixedSize()
    }

    /// What the main button will ask for and how long the copy stays.
    @ViewBuilder
    private var note: some View {
        if !inTrash, primary != nil {
            VStack(alignment: .leading, spacing: 2) {
                Text("Copying asks for Touch ID")
                Text("Clears from the clipboard after \(clipboard.clearAfterSeconds()) s")
            }
            .font(.system(size: 12))
            .foregroundStyle(Palette.textMuted)
            .fixedSize()
        }
    }
}

/// The codes of a `recoveryCodes` item, one row each: masked until "Reveal
/// All" (one Touch ID, hidden again after the same countdown as any reveal),
/// a copy button that marks the code used, and a checkbox for the used
/// state, which is metadata and needs no Touch ID.
struct RecoveryCodesSection: View {
    /// At or below this many unused codes the row and this section warn.
    static let lowCount = 2

    let item: SecretItem
    let model: ItemDetailViewModel
    let actions: ItemActions
    let inTrash: Bool
    @State private var confirmExport = false

    var body: some View {
        let codes = model.revealedValue("codes")?.split(separator: "\n").map(String.init)
        let used = item.usedRecoveryCodes
        let remaining = item.remainingRecoveryCodes
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Recovery Codes").font(.system(size: 14, weight: .semibold)).foregroundStyle(Palette.text)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Text("\(remaining) of \(item.recoveryCodeCount) left").foregroundStyle(Palette.textSoft)
                if let left = model.revealCountdown[.init(field: "codes", slot: 0)] {
                    Text("\(left)s").font(.caption2.monospacedDigit()).foregroundStyle(Palette.textMuted)
                }
                Button(codes == nil ? "Reveal All" : "Hide", systemImage: codes == nil ? "eye" : "eye.slash") {
                    Task {
                        do { try await model.toggleReveal("codes") } catch { actions.report(error) }
                    }
                }
                .buttonStyle(.borderless)
                .help(codes == nil ? "Reveal (Touch ID)" : "Hide")
            }
            VStack(spacing: 0) {
                ForEach(0..<(codes?.count ?? item.recoveryCodeCount), id: \.self) { offset in
                    row(index: offset + 1, code: codes?[offset], usedOn: used[offset + 1])
                        .padding(.vertical, 7)
                        .overlay(alignment: .top) { Palette.line.frame(height: 1) }
                }
            }
            if !inTrash {
                if remaining <= Self.lowCount {
                    warning(remaining)
                }
                Button("Export as .txt…", systemImage: "square.and.arrow.up") { confirmExport = true }
                    .secondaryButton()
            }
        }
        .card()
        .confirmationDialog("Export as a plain .txt file?", isPresented: $confirmExport) {
            Button("Export Unencrypted File") { actions.exportRecoveryCodes(item) }
        } message: {
            Text("The file will contain every code in plain text. Print it or move it somewhere safe, then delete it.")
        }
    }

    private func row(index: Int, code: String?, usedOn: Date?) -> some View {
        HStack(spacing: 10) {
            Text(verbatim: "\(index)")
                .font(.body.monospacedDigit())
                .foregroundStyle(Palette.textMuted)
                .frame(width: 24, alignment: .trailing)
            Group {
                if let code {
                    Text(verbatim: code)
                        .font(.system(.body, design: .monospaced))
                        .textSelection(.enabled)
                        .strikethrough(usedOn != nil)
                        .revealedBorder()
                } else {
                    Text(verbatim: "•••• ••••").accessibilityLabel("Hidden")
                }
            }
            .foregroundStyle(usedOn == nil ? Palette.text : Palette.textMuted)
            if let usedOn {
                Text("used \(usedOn, format: .dateTime.day().month().year())")
                    .font(.caption)
                    .foregroundStyle(Palette.textMuted)
            }
            Spacer()
            if !inTrash {
                Button { actions.copyRecoveryCode(item, index: index) } label: { Image(systemName: "doc.on.doc") }
                    .buttonStyle(.borderless)
                    .foregroundStyle(Palette.textMuted)
                    .help("Copy and mark as used (Touch ID)")
                    .accessibilityLabel("Copy and mark as used (Touch ID)")
                Toggle("Used", isOn: Binding(
                    get: { usedOn != nil },
                    set: { actions.setRecoveryCode(item, index: index, used: $0) }
                ))
                .toggleStyle(.checkbox)
                .tint(Palette.control)
                .labelsHidden()
                .help("Used")
            }
        }
    }

    private func warning(_ remaining: Int) -> some View {
        HStack {
            Label(remaining == 0 ? "No unused codes left — generate a new set" : "Only \(remaining) codes left — generate a new set",
                  systemImage: "exclamationmark.triangle")
                .foregroundStyle(remaining == 0 ? Palette.danger : Palette.warning)
            Spacer()
            if let value = item.url, let url = URL(string: value.hasPrefix("http") ? value : "https://\(value)") {
                Link(value, destination: url).foregroundStyle(Palette.accent).lineLimit(1)
            }
        }
    }
}
