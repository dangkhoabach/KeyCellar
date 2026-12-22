import Foundation

/// The Rotation page: every item by when it expires. Nothing is left out, so
/// an item already past its date and one without a date are found there too.
public struct RotationPlan: Equatable, Sendable {
    /// How far the page's axis reaches.
    public static let axisDays = 90
    /// Days left that count as due now: the badge, the headline, the main button.
    public static let dueDays = 7

    public struct Entry: Equatable, Identifiable, Sendable {
        public let item: SecretItem
        public let daysLeft: Int
        public var id: String { item.id }
        public var isDue: Bool { daysLeft <= RotationPlan.dueDays }
    }

    public private(set) var overdue: [Entry] = []
    /// From today to `axisDays` ahead, the soonest first.
    public private(set) var upcoming: [Entry] = []
    public private(set) var later: [Entry] = []
    public private(set) var undated: [SecretItem] = []

    public var dueCount: Int { overdue.count + upcoming.count(where: \.isDue) }

    public init(items: [SecretItem], now: Date = Date(), calendar: Calendar = .current) {
        for item in items where item.deletedAt == nil {
            guard let expires = item.expiresAt else {
                undated.append(item)
                continue
            }
            let entry = Entry(item: item, daysLeft: Self.daysLeft(until: expires, now: now, calendar: calendar))
            switch entry.daysLeft {
            case ..<0: overdue.append(entry)
            case ...Self.axisDays: upcoming.append(entry)
            default: later.append(entry)
            }
        }
        let soonestFirst: (Entry, Entry) -> Bool = { ($0.item.expiresAt!, $0.item.title) < ($1.item.expiresAt!, $1.item.title) }
        overdue.sort(by: soonestFirst)
        upcoming.sort(by: soonestFirst)
        later.sort(by: soonestFirst)
    }

    /// Calendar days, not 24-hour spans: a key that expires tomorrow morning
    /// has one day left all of today. Negative once the date has passed.
    public static func daysLeft(until date: Date, now: Date = Date(), calendar: Calendar = .current) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)).day ?? 0
    }

    /// A row under the axis for each label, so that none covers another and no
    /// line down to a lower row runs through a label above it: of two that
    /// touch, the later one is the upper. Where more than `rows` would be
    /// needed the latest gives up its label (`nil`), never the most urgent.
    /// `starts` are the labels' left edges, in ascending order.
    public static func rows(starts: [Double], widths: [Double], rows: Int) -> [Int?] {
        var labelled = Array(starts.indices)
        while true {
            var row: [Int: Int] = [:]
            for (position, index) in labelled.enumerated().reversed() {
                let touching = labelled[(position + 1)...].prefix { starts[$0] < starts[index] + widths[index] }
                row[index] = touching.compactMap { row[$0] }.max().map { $0 + 1 } ?? 0
            }
            guard let full = labelled.last(where: { row[$0]! >= rows }), let position = labelled.firstIndex(of: full) else {
                return starts.indices.map { row[$0] }
            }
            labelled.remove(at: labelled[(position + 1)...].firstIndex { row[$0] == 0 } ?? position)
        }
    }
}

/// The versions a secret has had, as parts of the time from the first one to
/// the expiry date. Dates only: the values stay sealed.
public struct RotationHistory: Equatable, Sendable {
    public struct Version: Equatable, Sendable {
        public let since: Date
        /// Position in the whole span, 0 to 1.
        public let start: Double
        public let end: Double
    }

    /// Oldest first; the last one is in use now.
    public let versions: [Version]

    /// `dates` are when each stored version was put in, in any order.
    public init(dates: [Date], expiresAt: Date?, now: Date = Date()) {
        let dates = dates.sorted()
        guard let first = dates.first else {
            versions = []
            return
        }
        let last = max(expiresAt ?? now, now)
        let span = max(last.timeIntervalSince(first), 1)
        versions = dates.indices.map { index in
            let end = index + 1 < dates.count ? dates[index + 1] : max(now, dates[index])
            return Version(since: dates[index],
                           start: dates[index].timeIntervalSince(first) / span,
                           end: min(end.timeIntervalSince(first) / span, 1))
        }
    }
}
