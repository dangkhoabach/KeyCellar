import Foundation
import Testing
@testable import KeyCellarCore

@Suite struct RotationPlanTests {
    private let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh")!
        return c
    }()
    /// 22 December 2026, 21:00.
    private var now: Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: 22, hour: 21))! }

    private func item(_ title: String, inDays days: Int?, deleted: Bool = false) -> SecretItem {
        var i = makeItem(title, expiresAt: days.map { calendar.date(byAdding: .day, value: $0, to: now)! })
        if deleted { i.deletedAt = now }
        return i
    }

    @Test func everyItemLandsInOneGroupAndNoneIsLost() {
        let plan = RotationPlan(items: [
            item("far", inDays: 91), item("edge", inDays: 90), item("week", inDays: 7), item("eight", inDays: 8),
            item("today", inDays: 0), item("past", inDays: -1), item("long past", inDays: -40),
            item("never", inDays: nil), item("trashed", inDays: 1, deleted: true),
        ], now: now, calendar: calendar)
        #expect(plan.overdue.map(\.item.title) == ["long past", "past"])
        #expect(plan.upcoming.map(\.item.title) == ["today", "week", "eight", "edge"])
        #expect(plan.later.map(\.item.title) == ["far"])
        #expect(plan.undated.map(\.title) == ["never"])
        #expect(plan.dueCount == 4, "two overdue, today and the one in a week")
    }

    @Test func daysAreCalendarDays() {
        let tomorrowMorning = calendar.date(from: DateComponents(year: 2026, month: 12, day: 23, hour: 1))!
        let thisMorning = calendar.date(from: DateComponents(year: 2026, month: 12, day: 22, hour: 1))!
        #expect(RotationPlan.daysLeft(until: tomorrowMorning, now: now, calendar: calendar) == 1)
        #expect(RotationPlan.daysLeft(until: thisMorning, now: now, calendar: calendar) == 0)
    }

    @Test func labelsNeverCoverEachOther() {
        let rows = { (starts: [Double], count: Int) in
            RotationPlan.rows(starts: starts, widths: starts.map { _ in 100 }, rows: count)
        }
        #expect(rows([0, 200, 400], 2) == [0, 0, 0], "with room, all in the first row")
        #expect(rows([0, 50], 2) == [1, 0], "the later one above, clear of the line of the earlier")
        #expect(rows([0, 50, 90], 2) == [1, 0, nil], "the most urgent keep their labels")
        #expect(rows([10, 10, 10, 10, 10], 3) == [2, 1, 0, nil, nil])
        #expect(rows([], 2) == [])
    }

    @Test func historyCoversTheTimeFromTheFirstVersionToTheExpiry() {
        let day = { (n: Double) in Date(timeIntervalSince1970: n * 86_400) }
        let history = RotationHistory(dates: [day(50), day(0), day(20)], expiresAt: day(100), now: day(75))
        #expect(history.versions.map(\.since) == [day(0), day(20), day(50)])
        #expect(history.versions.map(\.start) == [0, 0.2, 0.5])
        #expect(history.versions.map(\.end) == [0.2, 0.5, 0.75])
        // Past its date, or without one, the version in use reaches the end.
        #expect(RotationHistory(dates: [day(0)], expiresAt: day(10), now: day(20)).versions.map(\.end) == [1])
        #expect(RotationHistory(dates: [day(0)], expiresAt: nil, now: day(20)).versions.map(\.end) == [1])
        #expect(RotationHistory(dates: [], expiresAt: day(10), now: day(0)).versions.isEmpty)
    }
}
