import KeyCellarCore
import SwiftUI

struct ItemRowView: View {
    let item: SecretItem
    let projectName: String?
    let isSelected: Bool
    /// In Recently Used the time matters more than the project.
    var showsLastUse = false
    /// A narrow column drops the ring: the days say the same, and the name
    /// needs the room.
    var showsRing = true

    var body: some View {
        HStack(spacing: 12) {
            ItemKey(itemId: item.id, height: 14, color: isSelected ? Palette.accent : Palette.textMuted)
                .frame(width: 52, height: 34)
                .background(Palette.tile, in: RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 5) {
                    Text(item.title)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(Palette.text)
                        .lineLimit(1)
                        .help(item.title)
                    if item.favorite {
                        Image(systemName: "star.fill").font(.system(size: 9)).foregroundStyle(Palette.accent)
                            .accessibilityLabel("Favorite")
                    }
                }
                HStack(spacing: 5) {
                    if let environment = item.environment {
                        Circle().fill(environment.color).frame(width: 7, height: 7)
                            .help(environment.title)
                            .accessibilityLabel(environment.title)
                    }
                    subtitle.lineLimit(1)
                }
                .font(.system(size: 12))
                .foregroundStyle(Palette.textMuted)
            }
            // The name before the empty space next to it.
            .layoutPriority(1)
            Spacer(minLength: 0)
            if item.kind == .recoveryCodes {
                let left = item.remainingRecoveryCodes
                Text(left == 0 ? "none left" : "\(left) left")
                    .fixedSize()
                    .layoutPriority(2)
                    .font(.system(size: 12, weight: left <= RecoveryCodesSection.lowCount ? .semibold : .regular))
                    .foregroundStyle(left == 0 ? Palette.danger : left <= RecoveryCodesSection.lowCount ? Palette.warning : Palette.textMuted)
            } else if let expires = item.expiresAt {
                ExpiryMark(daysLeft: RotationPlan.daysLeft(until: expires), showsRing: showsRing)
                    .layoutPriority(2)
            }
        }
        .frame(height: 48)
        .accessibilityElement(children: .combine)
    }

    private var subtitle: Text {
        let name: Text = if let service = item.service, !service.isEmpty { Text(verbatim: service) }
            else if let username = item.username, !username.isEmpty { Text(verbatim: username) }
            else { Text(item.kind.singularTitle) }
        if showsLastUse, let used = item.lastUsedAt {
            return Text("\(name) · \(Text(used, format: .relative(presentation: .named)))")
        }
        return projectName.map { Text("\(name) · \(Text(verbatim: $0))") } ?? name
    }
}

/// How long until a date, in words. A colour never says it alone.
enum DaysLeft {
    static func color(_ days: Int) -> Color {
        days < 0 ? Palette.danger : days <= RotationPlan.dueDays ? Palette.warning : Palette.textMuted
    }

    /// "37 days", for the narrow list column.
    static func short(_ days: Int) -> Text {
        days < 0 ? Text("expired") : days == 0 ? Text("today") : Text("\(days) days")
    }

    /// "37 days left".
    static func long(_ days: Int) -> Text {
        days < 0 ? Text("Expired \(-days) days ago") : days == 0 ? Text("Expires today") : Text("\(days) days left")
    }

    /// "in 37 days", under a key on the axis.
    static func ahead(_ days: Int) -> Text {
        days == 0 ? Text("today") : days == 1 ? Text("tomorrow") : Text("in \(days) days")
    }
}

/// The days left in words, and a ring that empties over the last 90.
struct ExpiryMark: View {
    let daysLeft: Int
    var showsRing = true

    var body: some View {
        HStack(spacing: 10) {
            DaysLeft.short(daysLeft)
                .font(.system(size: 12, weight: daysLeft <= RotationPlan.dueDays ? .semibold : .regular))
                .monospacedDigit()
                .foregroundStyle(DaysLeft.color(daysLeft))
                .fixedSize()
            if showsRing {
                ZStack {
                    Circle().stroke(Palette.track, lineWidth: 3)
                    Circle()
                        .trim(from: 0, to: min(max(Double(daysLeft), 1) / Double(RotationPlan.axisDays), 1))
                        .stroke(daysLeft <= RotationPlan.dueDays ? DaysLeft.color(daysLeft) : Palette.accent,
                                style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                .frame(width: 18, height: 18)
                .accessibilityHidden(true)
            }
        }
    }
}
