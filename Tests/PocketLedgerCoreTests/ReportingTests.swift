import PocketLedgerCore
import XCTest

/// Period totals, category breakdowns, trends and search (FR-24 – FR-27).
final class ReportingTests: XCTestCase {
    func testDateRangeTotals() throws {
        var h = LedgerHarness()
        try h.record(.expense, rs(100), on: "2026-11-30")
        try h.record(.expense, rs(200), on: "2026-12-01")
        try h.record(.expense, rs(300), on: "2026-12-31")
        try h.record(.expense, rs(400), on: "2027-01-01")

        XCTAssertEqual(h.ledger.totals(in: h.december).spent, rs(500), "Range ends are inclusive")
    }

    func testCategoryTotalsMatchEntriesAndExcludeLoans() throws {
        var h = LedgerHarness()
        try h.record(.expense, rs(450), category: "Food")
        try h.record(.expense, rs(550), category: "Food")
        try h.record(.expense, rs(250), category: "Transport")
        try h.record(.expense, rs(250))
        try h.debt(.lend, rs(5_000), with: "Ali")

        let breakdown = h.ledger.categoryBreakdown(.expense, in: h.december)
        XCTAssertEqual(breakdown.map(\.name), ["Food", "No category", "Transport"])
        XCTAssertEqual(breakdown.first?.amount, rs(1_000))
        XCTAssertEqual(breakdown.first?.count, 2)
        XCTAssertEqual(breakdown.reduce(0) { $0 + $1.amount }, h.ledger.totals(in: h.december).spent)
        XCTAssertEqual(breakdown.first!.share, 1_000.0 / 1_500.0, accuracy: 0.0001)
    }

    func testTrendExcludesLoansAndRepayments() throws {
        var h = LedgerHarness()
        try h.record(.expense, rs(100), on: "2026-12-02")
        try h.record(.income, rs(900), on: "2026-12-02")
        let loan = try h.debt(.lend, rs(1_000), with: "Ali", on: "2026-12-02")
        try h.repay(loan, rs(1_000), on: "2026-12-03")

        let trend = h.ledger.trend(in: DayRange(start: day("2026-12-01"), end: day("2026-12-07")))
        XCTAssertEqual(trend.count, 7)
        XCTAssertEqual(trend[1].spent, rs(100))
        XCTAssertEqual(trend[1].received, rs(900))
        XCTAssertEqual(trend[2].received, 0)
    }

    func testTrendUsesMonthsForLongRanges() {
        let h = LedgerHarness()
        let trend = h.ledger.trend(in: DayRange(start: day("2026-01-01"), end: day("2026-12-15")))
        XCTAssertEqual(trend.count, 12)
        XCTAssertEqual(trend.last?.range, DayRange(start: day("2026-12-01"), end: day("2026-12-15")))
    }

    func testPeriods() {
        let calendar = LedgerHarness().ledger.calendar // weeks start on Monday in the harness
        let today = day("2026-12-16") // a Wednesday

        XCTAssertEqual(Period.thisWeek.range(today: today, calendar: calendar), DayRange(start: day("2026-12-14"), end: today))
        XCTAssertEqual(Period.thisMonth.range(today: today, calendar: calendar), DayRange(start: day("2026-12-01"), end: today))
        XCTAssertEqual(Period.lastMonth.range(today: today, calendar: calendar), DayRange(start: day("2026-11-01"), end: day("2026-11-30")))
        XCTAssertEqual(Period.thisYear.range(today: today, calendar: calendar), DayRange(start: day("2026-01-01"), end: today))
    }

    func testSearchAndFilters() throws {
        var h = LedgerHarness()
        try h.record(.expense, rs(450), category: "Food", note: "Lunch at cafe")
        try h.record(.expense, rs(200), on: "2026-11-02", category: "Transport", note: "Bus")
        try h.record(.income, rs(5_000), category: "Allowance")
        let loan = try h.debt(.lend, rs(1_000), with: "Ali Raza")

        XCTAssertEqual(h.ledger.entries(matching: EntryQuery(text: "lunch")).count, 1)
        XCTAssertEqual(h.ledger.entries(matching: EntryQuery(text: "raza")).count, 1, "Search covers people")
        XCTAssertEqual(h.ledger.entries(matching: EntryQuery(text: "food")).count, 1, "Search covers categories")
        XCTAssertEqual(h.ledger.entries(matching: EntryQuery(kinds: [.expense])).count, 2)
        XCTAssertEqual(h.ledger.entries(matching: EntryQuery(categoryID: h.category("Transport").id)).count, 1)
        XCTAssertEqual(h.ledger.entries(matching: EntryQuery(personID: loan.personID)).count, 1)
        XCTAssertEqual(h.ledger.entries(matching: EntryQuery(range: h.december)).count, 3)

        h.apply(try h.ledger.void(loan.id))
        XCTAssertEqual(h.ledger.entries(matching: EntryQuery()).count, 3)
        XCTAssertEqual(h.ledger.entries(matching: EntryQuery(includeVoid: true)).count, 4)
    }

    func testNewestEntriesComeFirst() throws {
        var h = LedgerHarness()
        try h.record(.expense, rs(1), on: "2026-12-01", note: "old")
        try h.record(.expense, rs(1), on: "2026-12-09", note: "new")
        XCTAssertEqual(h.ledger.entries.map(\.note), ["new", "old"])
    }

    func testTitles() throws {
        var h = LedgerHarness()
        let food = try h.record(.expense, rs(1), category: "Food")
        let loan = try h.debt(.lend, rs(10), with: "Ali")
        try h.repay(loan, rs(5))

        XCTAssertEqual(h.ledger.title(for: food), "Food")
        XCTAssertEqual(h.ledger.title(for: loan), "Lent to Ali")
        XCTAssertEqual(h.ledger.title(for: h.ledger.entries.first { $0.kind == .repaymentReceived }!), "Ali paid you back")
    }
}
