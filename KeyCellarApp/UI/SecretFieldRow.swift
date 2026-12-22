import KeyCellarCore
import SwiftUI

/// One line of an item's page: the name, the value, and what can be done with
/// it at the trailing edge. Draws the line under itself; the card cuts off the
/// last one.
struct FieldRow<Content: View, Actions: View>: View {
    let label: Text
    var labelWidth: CGFloat = 110
    @ViewBuilder let content: Content
    @ViewBuilder let actions: Actions

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            label
                .foregroundStyle(Palette.textMuted)
                .lineLimit(2)
                .frame(width: labelWidth, alignment: .leading)
            content
                .font(.system(size: 13.5))
                .foregroundStyle(Palette.text)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 10) { actions }
                .buttonStyle(.borderless)
                .foregroundStyle(Palette.textMuted)
        }
        .padding(.vertical, 12)
        .overlay(alignment: .bottom) { Palette.line.frame(height: 1) }
    }
}

/// The rows of a card, without a line after the last.
struct FieldCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) { content }
            .padding(.bottom, -1)
            .clipped()
            .padding(.horizontal, 20)
            .padding(.vertical, 3)
            .card(padding: 0)
    }
}

/// A masked value with reveal and copy buttons. Revealed text is monospaced
/// inside a yellow border with a countdown, then hides itself.
struct SecretFieldRow: View {
    /// A `Text` so template labels are localized while `.env` KEY names stay verbatim.
    let label: Text
    let field: String
    var slot = 0
    var multiline = false
    var labelWidth: CGFloat = 110
    let model: ItemDetailViewModel
    let onCopy: () -> Void
    let onError: (any Error) -> Void

    var body: some View {
        FieldRow(label: label, labelWidth: labelWidth) {
            if let value = model.revealedValue(field, slot: slot) {
                Text(value)
                    .font(.system(.body, design: .monospaced))
                    .textSelection(.enabled)
                    .lineLimit(multiline ? nil : 1)
                    .revealedBorder()
            } else {
                Text(verbatim: "••••••••••••••••")
                    .tracking(1.5)
                    .foregroundStyle(Palette.textSoft)
                    // One line in a narrow column: what does not fit is cut
                    // off, neither wrapped nor ended with an ellipsis.
                    .fixedSize()
                    .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                    .clipped()
                    .accessibilityLabel("Hidden")
            }
        } actions: {
            if let left = model.revealCountdown[.init(field: field, slot: slot)] {
                Text("\(left)s").font(.caption2.monospacedDigit())
            }
            Button {
                Task {
                    do { try await model.toggleReveal(field, slot: slot) } catch { onError(error) }
                }
            } label: {
                Image(systemName: model.isRevealed(field, slot: slot) ? "eye.slash" : "eye")
            }
            .help(model.isRevealed(field, slot: slot) ? "Hide" : "Reveal (Touch ID)")
            .accessibilityLabel(model.isRevealed(field, slot: slot) ? "Hide \(label)" : "Reveal \(label)")
            Button(action: onCopy) {
                Image(systemName: "doc.on.doc")
            }
            .help("Copy (Touch ID)")
            .accessibilityLabel("Copy \(label)")
        }
    }
}

extension View {
    /// The mark of a value shown in the clear.
    func revealedBorder() -> some View {
        padding(.horizontal, 6)
            .padding(.vertical, 3)
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Palette.keyFill))
    }
}
