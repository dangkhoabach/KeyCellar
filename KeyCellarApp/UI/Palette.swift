import KeyCellarCore
import SwiftUI

/// The app's colours, taken from the yellow of its icon, each with a light
/// and a dark value. Text colours reach 4.5:1 on every background here, and on
/// a selected row.
enum Palette {
    static let window = dynamic(light: 0xFBFBF8, dark: 0x171612)
    static let sidebar = dynamic(light: 0xF4F3EE, dark: 0x1F1D17)
    static let card = dynamic(light: 0xFFFFFF, dark: 0x24221C)
    static let tile = dynamic(light: 0xF3F1EC, dark: 0x302E27)
    static let track = dynamic(light: 0xE4E1D8, dark: 0x3E3B32)
    static let line = dynamic(light: 0xE8E6DE, dark: 0x35332C)
    static let edge = dynamic(light: 0xD4D0C4, dark: 0x49463C)

    static let text = dynamic(light: 0x221F16, dark: 0xF3F4F6)
    static let textSoft = dynamic(light: 0x4D493D, dark: 0xD0CEC8)
    static let textMuted = dynamic(light: 0x6C685A, dark: 0xAEAA9F)

    /// Fill of the main button, the same in both modes, with `ink` on it.
    static let yellow = Color(nsColor: rgb(0xFACC15))
    static let ink = Color(nsColor: rgb(0x241B00))
    /// Yellow as text or a small glyph: the light mode needs it darker.
    static let accent = dynamic(light: 0x7A5600, dark: 0xFACC15)
    /// Yellow as a large shape.
    static let keyFill = dynamic(light: 0xC99700, dark: 0xFACC15)
    /// Checkboxes and segmented controls, where macOS puts white on the tint.
    static let control = dynamic(light: 0x7A5600, dark: 0x8F6D00)
    static let selection = yellow.opacity(0.17)

    static let warning = dynamic(light: 0xA8500A, dark: 0xFDBA4D)
    static let danger = dynamic(light: 0xC52A2A, dark: 0xFF8A8A)
    static let good = dynamic(light: 0x137638, dark: 0x4ADE80)

    private static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            rgb(appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light)
        })
    }

    private static func rgb(_ hex: UInt32) -> NSColor {
        NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

// MARK: - Components

/// Yellow, Liquid Glass on macOS 26. While disabled, or in a window that is not
/// in front, macOS drops the yellow, and the dark label would be lost on the
/// grey left. `.disabled` goes after `.primaryButton()`, to be seen here.
private struct PrimaryButton: ViewModifier {
    @Environment(\.controlActiveState) private var activeState
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        let label = content
            .tint(Palette.yellow)
            .foregroundStyle(activeState == .inactive || !isEnabled ? Palette.textSoft : Palette.ink)
            .buttonBorderShape(.capsule)
        if #available(macOS 26, *) {
            label.buttonStyle(.glassProminent)
        } else {
            label.buttonStyle(.borderedProminent)
        }
    }
}

extension View {
    /// The one main button of a screen.
    func primaryButton() -> some View { modifier(PrimaryButton()) }

    @ViewBuilder
    func secondaryButton() -> some View {
        if #available(macOS 26, *) {
            // Without this a glass button takes the parent's tint as its fill.
            buttonStyle(.glass).tint(nil as Color?).buttonBorderShape(.capsule)
        } else {
            buttonStyle(.bordered).buttonBorderShape(.capsule)
        }
    }

    /// Hides what scrolls up behind the toolbar: the window's title bar is
    /// transparent, and rows would show through the search field and buttons.
    func staysBelowToolbar(_ background: Color = Palette.window) -> some View {
        overlay(alignment: .top) {
            Color.clear.frame(height: 0)
                .background(background, ignoresSafeAreaEdges: .top)
                .allowsHitTesting(false)
        }
    }

    /// The well of a multi-line text field, warm like the rest.
    func editorBackground() -> some View {
        scrollContentBackground(.hidden)
            .background(Palette.tile, in: RoundedRectangle(cornerRadius: 8))
    }

    func card(padding: CGFloat = 20) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Palette.line))
    }
}

extension View {
    /// A form whose sections are the app's cards. The system's grouped form
    /// paints gray groups of its own whatever row background it is given;
    /// macOS 14 can't take a form apart, so it keeps that one.
    @ViewBuilder
    func cardForm() -> some View {
        if #available(macOS 15, *) {
            ScrollView { formStyle(CardForm()) }
        } else {
            formStyle(.grouped).scrollContentBackground(.hidden)
        }
    }
}

@available(macOS 15, *)
private struct CardForm: FormStyle {
    func makeBody(configuration: Configuration) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            ForEach(sections: configuration.content) { section in
                VStack(alignment: .leading, spacing: 8) {
                    if !section.header.isEmpty {
                        section.header
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.textSoft)
                            .accessibilityAddTraits(.isHeader)
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(section.content) { row in
                            row
                                .frame(maxWidth: .infinity, minHeight: 24, alignment: .leading)
                                .padding(.vertical, 9)
                            if row.id != section.content.last?.id {
                                Palette.line.frame(height: 1)
                            }
                        }
                    }
                    .padding(.vertical, 4)
                    .padding(.horizontal, 18)
                    .card(padding: 0)
                }
            }
        }
        .padding(.horizontal, 22)
        .padding(.top, 8)
        .padding(.bottom, 22)
        .labeledContentStyle(CardRow())
        .toggleStyle(CardRowSwitch())
        // Menus and buttons stay gray; the switches take the accent back.
        .tint(nil as Color?)
    }
}

/// The name at the start of the line, its value or control at the end. The
/// colour is on the name alone: around a menu it darkens the menu's own fill.
private struct CardRow: LabeledContentStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 12) {
            configuration.label.foregroundStyle(Palette.text)
            Spacer(minLength: 0)
            configuration.content
        }
    }
}

private struct CardRowSwitch: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 12) {
            // The switch says it.
            configuration.label.foregroundStyle(Palette.text).accessibilityHidden(true)
            Spacer(minLength: 0)
            Toggle(configuration).labelsHidden().toggleStyle(.switch).controlSize(.small).tint(Palette.control)
        }
    }
}

/// A picker as a form's row; on its own, a picker sits right beside its name.
struct RowPicker<Selection: Hashable, Content: View>: View {
    let title: LocalizedStringKey
    @Binding var selection: Selection
    @ViewBuilder let content: Content

    init(_ title: LocalizedStringKey, selection: Binding<Selection>, @ViewBuilder content: () -> Content) {
        self.title = title
        _selection = selection
        self.content = content()
    }

    var body: some View {
        LabeledContent(title) {
            Picker(title, selection: $selection) { content }.labelsHidden().fixedSize()
        }
    }
}

/// The selection pill of the sidebar and the item list. The system's own is
/// the accent colour at full strength with white text on it, unreadable on
/// yellow, so `PlainTableSelection` turns it off and this is drawn instead.
struct RowSelection: View {
    let isSelected: Bool

    var body: some View {
        RoundedRectangle(cornerRadius: 10)
            .fill(isSelected ? Palette.selection : .clear)
            .padding(.horizontal, 10)
    }
}

/// Placed behind a `List` row: turns off the selection highlight of the table
/// the row is in. The keyboard and VoiceOver still move the selection.
struct PlainTableSelection: NSViewRepresentable {
    final class Finder: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            var view = superview
            while let current = view {
                if let table = current as? NSTableView {
                    // Not while the table is laying its rows out.
                    DispatchQueue.main.async { table.selectionHighlightStyle = .none }
                    return
                }
                view = current.superview
            }
        }
    }

    func makeNSView(context: Context) -> Finder { Finder() }
    func updateNSView(_ nsView: Finder, context: Context) {}
}

/// A short label on a tint of its own colour: the kind, the environment, a tag.
struct Chip: View {
    let text: Text
    var color = Palette.textSoft
    var background: Color?

    var body: some View {
        text
            .font(.system(size: 11.5, weight: .semibold))
            .lineLimit(1)
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .frame(height: 21)
            .background(background ?? color.opacity(0.14), in: RoundedRectangle(cornerRadius: 7))
            .fixedSize()
    }
}

/// A key cap, for the shortcuts named under the quick search.
struct KeyCap: View {
    let symbol: String

    var body: some View {
        Text(verbatim: symbol)
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(Palette.textSoft)
            .padding(.horizontal, 7)
            .frame(height: 21)
            .background(Palette.tile, in: RoundedRectangle(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Palette.edge))
    }
}

extension DeploymentEnvironment {
    var chip: Chip { Chip(text: Text(title), color: color) }
}
