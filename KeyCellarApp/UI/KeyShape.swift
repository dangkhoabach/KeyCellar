import KeyCellarCore
import SwiftUI

/// The key of an item: a ring and a blade whose teeth come from the item's
/// id (`KeyCut`). Drawn from its height, so the ring stays round; the blade
/// takes the rest of the width.
struct KeyShape: Shape {
    let cut: KeyCut

    func path(in rect: CGRect) -> Path {
        let h = rect.height
        let bladeTop = rect.minY + h * 0.35
        let bladeLeft = rect.minX + h * 0.95
        let bladeWidth = max(rect.maxX - bladeLeft, 1)
        /// Lower edge of the blade between two teeth.
        let base = bladeTop + h * 0.2

        var ring = Path(ellipseIn: CGRect(x: rect.minX, y: rect.minY, width: h, height: h))
        ring = ring.subtracting(Path(ellipseIn: CGRect(x: rect.minX, y: rect.minY, width: h, height: h).insetBy(dx: h * 0.29, dy: h * 0.29)))

        var blade = Path()
        blade.move(to: CGPoint(x: bladeLeft, y: bladeTop))
        blade.addLine(to: CGPoint(x: rect.maxX, y: bladeTop))
        blade.addLine(to: CGPoint(x: rect.maxX, y: base))
        let step = bladeWidth / CGFloat(cut.depths.count)
        for (index, depth) in cut.depths.enumerated().reversed() {
            let left = bladeLeft + step * CGFloat(index)
            let y = base + h * (0.04 + 0.1 * CGFloat(depth))
            blade.addLine(to: CGPoint(x: left + step * 0.82, y: y))
            blade.addLine(to: CGPoint(x: left + step * 0.18, y: y))
        }
        blade.addLine(to: CGPoint(x: bladeLeft, y: base))
        blade.closeSubpath()
        return ring.union(blade)
    }
}

/// `KeyShape` at the proportions used across the app. Decoration for
/// VoiceOver: the item's name is always next to it.
struct ItemKey: View {
    let itemId: String
    let height: CGFloat
    var color = Palette.textMuted

    var body: some View {
        KeyShape(cut: KeyCut(itemId: itemId))
            .fill(color)
            .frame(width: height * 2.7, height: height)
            .accessibilityHidden(true)
    }
}
