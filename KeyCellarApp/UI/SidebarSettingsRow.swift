import SwiftUI

/// Settings, pinned under the sidebar's list as in the author's other apps:
/// below a line, in the same place however long the list grows. Drawn like a
/// sidebar row, with the same selection pill while Settings is open.
struct SidebarSettingsRow: View {
    var title = Text("Settings")
    var systemImage = "gearshape"
    let isSelected: Bool
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        VStack(spacing: 0) {
            Palette.line.frame(height: 1)
            Button(action: action) {
                // Icon column and spacing as the list's own rows, so the
                // titles line up.
                HStack(spacing: 6) {
                    Image(systemName: systemImage)
                        .font(.system(size: 16))
                        .foregroundStyle(isSelected ? Palette.accent : Palette.textMuted)
                        .frame(width: 22)
                    title.lineLimit(1).fontWeight(isSelected ? .semibold : .regular)
                }
                .foregroundStyle(isSelected ? Palette.text : Palette.textSoft)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 8)
                .frame(height: 32)
                .contentShape(Rectangle())
                .background(background, in: RoundedRectangle(cornerRadius: 10))
            }
            .buttonStyle(.plain)
            .onHover { isHovered = $0 }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
        }
        .background(Palette.sidebar)
    }

    private var background: Color {
        if isSelected { return Palette.selection }
        return isHovered ? Color.primary.opacity(0.06) : .clear
    }
}
