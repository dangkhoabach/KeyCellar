import KeyCellarCore
import SwiftUI

/// Every item by when it expires: the next 90 days on an axis, then a row for
/// each one. Items past their date come first, those without a date last.
struct RotationView: View {
    let model: ItemListViewModel
    let dueCount: Int
    let navigation: AppNavigationState
    let actions: ItemActions
    /// Selected, but not on the page yet.
    @State private var awaited: String?

    var body: some View {
        let plan = RotationPlan(items: model.items)
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(dueCount == 0 ? "Nothing to rotate this week" : "\(dueCount) keys to rotate this week")
                            .font(.system(size: 27, weight: .bold))
                            .foregroundStyle(Palette.text)
                            .accessibilityAddTraits(.isHeader)
                        Text("Everything with an expiry date, for the next 90 days.")
                            .foregroundStyle(Palette.textMuted)
                    }
                    if !plan.upcoming.isEmpty {
                        RotationAxis(entries: plan.upcoming, onOpen: open).card()
                    }
                    group("Past the date", plan.overdue)
                    group("Next 90 days", plan.upcoming)
                    group("Later", plan.later)
                    if !plan.undated.isEmpty {
                        rows("No expiry date") {
                            ForEach(plan.undated) { item in row(item, daysLeft: nil) }
                        }
                    }
                    if model.items.isEmpty {
                        Group {
                            if model.search.isEmpty {
                                ContentUnavailableView("No Items", systemImage: "key")
                            } else {
                                ContentUnavailableView.search(text: model.search)
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(.horizontal, 22)
                .padding(.top, 8)
                .padding(.bottom, 22)
                .opacity(model.isAwaitingItems ? 0 : 1)
            }
            // A reminder's click lands here with its item selected.
            .onChange(of: navigation.selectedItemId, initial: true) { _, id in
                guard let id else { return }
                if model.items.contains(where: { $0.id == id }) {
                    proxy.scrollTo(RowID(itemId: id), anchor: .center)
                } else {
                    // Not loaded yet, or hidden by a search left in the field.
                    awaited = id
                    if !model.search.isEmpty { model.search = "" }
                }
            }
            .onChange(of: model.items.map(\.id)) { _, ids in
                guard let id = awaited, ids.contains(id) else { return }
                awaited = nil
                proxy.scrollTo(RowID(itemId: id), anchor: .center)
            }
        }
        .onAppear { model.show(.section(.all)) }
    }

    /// A row to scroll to. A type of its own: the item's id would find its key
    /// on the axis first, and a string is not found inside a `ForEach` that
    /// already goes by strings.
    private struct RowID: Hashable { let itemId: String }

    @ViewBuilder
    private func group(_ title: LocalizedStringKey, _ entries: [RotationPlan.Entry]) -> some View {
        if !entries.isEmpty {
            rows(title) {
                ForEach(entries) { entry in row(entry.item, daysLeft: entry.daysLeft) }
            }
        }
    }

    private func rows(_ title: LocalizedStringKey, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Palette.textSoft)
                .accessibilityAddTraits(.isHeader)
            // Each row draws the line under it; the last one is cut off.
            VStack(spacing: 0) { content() }
                .padding(.bottom, -1)
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .card(padding: 0)
        }
    }

    private func row(_ item: SecretItem, daysLeft: Int?) -> some View {
        ViewThatFits(in: .horizontal) {
            rowContent(item, daysLeft: daysLeft, compact: false)
            rowContent(item, daysLeft: daysLeft, compact: true)
        }
        .padding(.leading, 20)
        .padding(.trailing, 16)
        .frame(height: 60)
        .background(navigation.selectedItemIds.contains(item.id) ? Palette.selection : .clear)
        .overlay(alignment: .bottom) { Palette.line.frame(height: 1) }
        .id(RowID(itemId: item.id))
    }

    private func rowContent(_ item: SecretItem, daysLeft: Int?, compact: Bool) -> some View {
        HStack(spacing: 12) {
            Button { open(item) } label: {
                HStack(spacing: 16) {
                    ItemKey(itemId: item.id, height: 16, color: daysLeft.map(keyColor) ?? Palette.textMuted)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(item.title).font(.system(size: 14, weight: .semibold)).foregroundStyle(Palette.text).help(item.title)
                        Group {
                            if let detail = [item.service, item.username].compactMap({ $0 }).first(where: { !$0.isEmpty }) {
                                Text(verbatim: detail)
                            } else {
                                Text(item.kind.singularTitle)
                            }
                        }
                        .font(.system(size: 12)).foregroundStyle(Palette.textMuted)
                    }
                    .lineLimit(1)
                    .frame(minWidth: 90, idealWidth: 170, maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Show in the vault")
            item.environment?.chip
            if let daysLeft {
                DaysLeft.long(daysLeft)
                    .fontWeight(daysLeft <= RotationPlan.dueDays ? .semibold : .regular)
                    .monospacedDigit()
                    .foregroundStyle(daysLeft <= RotationPlan.dueDays ? DaysLeft.color(daysLeft) : Palette.textSoft)
                    .fixedSize()
                    .frame(minWidth: 92, alignment: .trailing)
                let rotate = Button("Rotate…") { actions.beginRotate(item) }
                if daysLeft <= RotationPlan.dueDays { rotate.primaryButton() } else { rotate.secondaryButton() }
                Button { actions.markRotated(item) } label: {
                    if compact {
                        Label("Mark as Rotated", systemImage: "checkmark").labelStyle(.iconOnly)
                    } else {
                        Text("Mark as Rotated")
                    }
                }
                .secondaryButton()
                .help("The key was rotated elsewhere: reset the expiry without changing the stored value")
            } else {
                Button("Set a Date…") { actions.edit(item) }.secondaryButton()
            }
        }
        .controlSize(.large)
        .lineLimit(1)
    }

    private func keyColor(_ days: Int) -> Color {
        days <= RotationPlan.dueDays ? DaysLeft.color(days) : Palette.accent
    }

    private func open(_ item: SecretItem) {
        navigation.sidebarSelection = .section(.all)
        navigation.show(itemId: item.id)
    }
}

/// The next 90 days from left to right, each key hanging where it expires.
/// VoiceOver skips it: the rows under it say the same.
private struct RotationAxis: View {
    let entries: [RotationPlan.Entry]
    let onOpen: (SecretItem) -> Void
    @State private var width: CGFloat = 0

    private static let maxRows = 3
    private static let rowHeight: CGFloat = 66
    private static let keyHeight: CGFloat = 20
    private static let maxLabelWidth: CGFloat = 130
    /// The line meets the key in the middle of its ring.
    private static let ringCenter = keyHeight / 2

    var body: some View {
        // Narrower labels in a narrow window, so that more of them fit.
        let widths = entries.map { Self.labelWidth($0.item.title, max: min(Self.maxLabelWidth, width / 6)) }
        let starts = zip(entries, widths).map { max(min(x($0.daysLeft) - Self.ringCenter, width - $1), 0) }
        let rows = RotationPlan.rows(starts: starts.map(Double.init), widths: widths.map { Double($0) + 6 }, rows: Self.maxRows)
        ZStack(alignment: .topLeading) {
            Color.clear
            ticks
            Capsule().fill(Palette.track).frame(height: 6).offset(y: 26)
            Capsule().fill(Palette.warning).frame(width: x(RotationPlan.dueDays), height: 6).offset(y: 26)
            ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                if let row = rows[index] {
                    hangingKey(entry, start: starts[index], labelWidth: widths[index], row: row)
                } else {
                    Circle().fill(color(entry)).frame(width: 8, height: 8)
                        .offset(x: x(entry.daysLeft) - 4, y: 34)
                        .help(entry.item.title)
                }
            }
        }
        .frame(height: 44 + CGFloat((rows.compactMap { $0 }.max() ?? 0) + 1) * Self.rowHeight)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func hangingKey(_ entry: RotationPlan.Entry, start: CGFloat, labelWidth: CGFloat, row: Int) -> some View {
        let top = 54 + CGFloat(row) * Self.rowHeight
        let x = x(entry.daysLeft)
        color(entry).frame(width: 2, height: top - 29).offset(x: x - 1, y: 30)
        Button { onOpen(entry.item) } label: {
            VStack(alignment: .leading, spacing: 1) {
                // Near the right edge the label moves left; the key stays
                // under its line.
                ItemKey(itemId: entry.item.id, height: Self.keyHeight, color: color(entry))
                    .offset(x: max(min(x - Self.ringCenter, width - Self.keyHeight * 2.7), 0) - start)
                    .padding(.bottom, 4)
                Text(entry.item.title).font(.system(size: 12, weight: .semibold)).foregroundStyle(Palette.text)
                DaysLeft.ahead(entry.daysLeft)
                    .font(.system(size: 11.5, weight: entry.isDue ? .semibold : .regular))
                    .foregroundStyle(DaysLeft.color(entry.daysLeft))
            }
            .lineLimit(1)
            .frame(width: labelWidth, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(entry.item.title)
        .offset(x: start, y: top)
    }

    /// Today, then the 1st and the 15th of each month.
    private var ticks: some View {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let dates = (0...RotationPlan.axisDays).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
        return ForEach(Array(dates.enumerated()), id: \.offset) { days, date in
            let day = calendar.component(.day, from: date)
            if days == 0 {
                Text("Today").tickStyle()
            } else if day == 1 || day == 15, x(days) > 56, x(days) < width - 48 {
                Text(date, format: .dateTime.day().month(.abbreviated)).tickStyle().offset(x: x(days))
            }
        }
    }

    private func x(_ days: Int) -> CGFloat { width * CGFloat(days) / CGFloat(RotationPlan.axisDays) }

    private func color(_ entry: RotationPlan.Entry) -> Color { entry.isDue ? Palette.warning : Palette.accent }

    private static func labelWidth(_ title: String, max limit: CGFloat) -> CGFloat {
        let text = (title as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 12, weight: .semibold)]).width
        return max(min(text.rounded(.up) + 2, limit), keyHeight * 3.4)
    }
}

private extension Text {
    func tickStyle() -> some View {
        font(.system(size: 12, weight: .medium)).foregroundStyle(Palette.textMuted).fixedSize()
    }
}

/// On an item's page: the versions its main secret has had and the time left
/// for the one in use.
struct RotationCard: View {
    let item: SecretItem
    let versionDates: [Date]
    let actions: ItemActions
    let inTrash: Bool
    @State private var width: CGFloat = 0

    var body: some View {
        let versions = RotationHistory(dates: versionDates, expiresAt: item.expiresAt).versions
        VStack(alignment: .leading, spacing: 12) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    title
                    Spacer(minLength: 10)
                    expiry
                    markButton
                }
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 10) {
                        title
                        Spacer(minLength: 10)
                        markButton
                    }
                    expiry
                }
            }
            .font(.system(size: 12.5))
            if !versions.isEmpty { bar(versions) }
        }
        .card(padding: 18)
    }

    private var title: some View {
        Text("Rotation").font(.system(size: 14, weight: .semibold)).foregroundStyle(Palette.text)
            .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private var expiry: some View {
        if let expires = item.expiresAt {
            let days = RotationPlan.daysLeft(until: expires)
            Text("Expires \(Text(expires, format: .dateTime.day().month().year())) · \(DaysLeft.long(days))")
                .monospacedDigit()
                .foregroundStyle(days <= RotationPlan.dueDays ? DaysLeft.color(days) : Palette.textSoft)
        } else {
            Text("No expiry date").foregroundStyle(Palette.textMuted)
        }
    }

    @ViewBuilder
    private var markButton: some View {
        if item.expiresAt != nil, !inTrash {
            Button("Mark as Rotated") { actions.markRotated(item) }
                .controlSize(.small)
                .secondaryButton()
                .fixedSize()
                .help("The key was rotated elsewhere: reset the expiry without changing the stored value")
        }
    }

    private func bar(_ versions: [RotationHistory.Version]) -> some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            Rectangle().fill(Palette.track).frame(height: 10)
                .overlay(alignment: .leading) {
                    ZStack(alignment: .leading) {
                        ForEach(Array(versions.enumerated()), id: \.offset) { index, version in
                            let current = index == versions.count - 1
                            Rectangle()
                                .fill(current ? AnyShapeStyle(currentColor) : AnyShapeStyle(Palette.textMuted.opacity(index.isMultiple(of: 2) ? 0.4 : 0.6)))
                                .frame(width: max(width * (version.end - version.start) - (current ? 0 : 2), 2))
                                .offset(x: width * version.start)
                        }
                    }
                }
                .clipShape(Capsule())
            ForEach(Array(versions.enumerated()), id: \.offset) { index, version in
                if index == versions.count - 1 {
                    Text("In use since \(Text(version.since, format: .dateTime.day().month(.abbreviated)))")
                        .fontWeight(.semibold)
                        .foregroundStyle(Palette.accent)
                        .fixedSize()
                        // Kept inside the bar for a key put in a moment ago.
                        .alignmentGuide(.leading) { [width] label in -min(width * version.start, max(width - label.width, 0)) }
                        .padding(.top, 16)
                } else if width * (version.end - version.start) > 56 {
                    Text(version.since, format: .dateTime.day().month(.abbreviated))
                        .foregroundStyle(Palette.textMuted)
                        .fixedSize()
                        .offset(x: width * version.start, y: 16)
                }
            }
        }
        .font(.system(size: 11.5))
        .frame(height: 32)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Rotated \(versions.count - 1) times")
        .accessibilityValue("In use since \(Text(versions[versions.count - 1].since, format: .dateTime.day().month().year()))")
    }

    private var currentColor: Color {
        guard let expires = item.expiresAt else { return Palette.keyFill }
        let days = RotationPlan.daysLeft(until: expires)
        return days <= RotationPlan.dueDays ? DaysLeft.color(days) : Palette.yellow
    }
}
