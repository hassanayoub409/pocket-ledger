import PocketLedgerCore
import XCTest

/// Balance rules from SRS §3 and the acceptance tests in §12.3.
final class BalanceTests: XCTestCase {
    func testExpenseReducesBalanceAndCountsAsSpending() throws {
        var h = LedgerHarness(opening: rs(10_000))
        try h.record(.expense, rs(450), category: "Food")

        XCTAssertEqual(h.ledger.balance(), rs(9_550))
        XCTAssertEqual(h.ledger.totals(in: h.december).spent, rs(450))
    }

    func testIncomeIncreasesBalance() throws {
        var h = LedgerHarness(opening: rs(10_000))
        try h.record(.income, rs(5_000), category: "Allowance")

        XCTAssertEqual(h.ledger.balance(), rs(15_000))
        XCTAssertEqual(h.ledger.totals(in: h.december).received, rs(5_000))
    }

    func testLendingIsNotAnExpense() throws {
        var h = LedgerHarness(opening: rs(10_000))
        try h.debt(.lend, rs(1_000), with: "Ali")

        XCTAssertEqual(h.ledger.balance(), rs(9_000))
        XCTAssertEqual(h.ledger.owedToYou, rs(1_000))
        XCTAssertEqual(h.ledger.totals(in: h.december).spent, 0)
    }

    func testBorrowingIsNotIncome() throws {
        var h = LedgerHarness(opening: rs(5_000))
        try h.debt(.borrow, rs(2_000), with: "Sara")

        XCTAssertEqual(h.ledger.balance(), rs(7_000))
        XCTAssertEqual(h.ledger.youOwe, rs(2_000))
        XCTAssertEqual(h.ledger.totals(in: h.december).received, 0)
    }

    func testEveryKindMovesTheBalanceTheRightWay() {
        let up: [EntryKind] = [.income, .reimbursement, .borrow, .repaymentReceived]
        let down: [EntryKind] = [.expense, .lend, .repaymentMade]
        for kind in up { XCTAssertEqual(Entry(kind: kind, amount: 100, date: day("2026-12-01")).balanceImpact, 100, "\(kind)") }
        for kind in down { XCTAssertEqual(Entry(kind: kind, amount: 100, date: day("2026-12-01")).balanceImpact, -100, "\(kind)") }
        XCTAssertEqual(Entry(kind: .adjustment, amount: -250, date: day("2026-12-01")).balanceImpact, -250)
    }

    /// The worked example in SRS §7.1.
    func testSpecificationExampleLedger() throws {
        var h = LedgerHarness(opening: rs(10_000))
        try h.record(.expense, rs(450), note: "Lunch")
        try h.record(.expense, rs(200), note: "University fare")
        let loan = try h.debt(.lend, rs(1_000), with: "Friend A")
        try h.repay(loan, rs(500))
        try h.record(.income, rs(5_000), note: "Allowance")
        let borrowed = try h.debt(.borrow, rs(2_000), with: "Friend B")
        try h.repay(borrowed, rs(500))

        XCTAssertEqual(h.ledger.balance(), rs(15_350))
        XCTAssertEqual(h.ledger.owedToYou, rs(500))
        XCTAssertEqual(h.ledger.youOwe, rs(1_500))
        let totals = h.ledger.totals(in: h.december)
        XCTAssertEqual(totals.spent, rs(650))
        XCTAssertEqual(totals.received, rs(5_000))
    }

    func testBalanceMayGoNegative() throws {
        var h = LedgerHarness(opening: rs(100))
        try h.record(.expense, rs(450))
        XCTAssertEqual(h.ledger.balance(), rs(-350))
    }

    func testCancelledEntriesDoNotCount() throws {
        var h = LedgerHarness(opening: rs(1_000))
        let lunch = try h.record(.expense, rs(300))
        h.apply(try h.ledger.void(lunch.id))

        XCTAssertEqual(h.ledger.balance(), rs(1_000))
        XCTAssertEqual(h.ledger.totals(in: h.december).spent, 0)

        h.apply(try h.ledger.restore(lunch.id))
        XCTAssertEqual(h.ledger.balance(), rs(700))
    }

    func testEditingAnEntryUpdatesTotals() throws {
        var h = LedgerHarness(opening: rs(1_000))
        var lunch = try h.record(.expense, rs(300), category: "Food")
        lunch.amount = rs(350)
        lunch.date = day("2026-11-20")
        h.apply(try h.ledger.save(lunch))

        XCTAssertEqual(h.ledger.balance(), rs(650))
        XCTAssertEqual(h.ledger.totals(in: h.december).spent, 0)
        XCTAssertEqual(h.ledger.entries.count, 1)
    }

    func testBalanceCorrectionRecordsTheDifference() throws {
        var h = LedgerHarness(opening: rs(10_000))
        try h.record(.expense, rs(450))
        h.apply(try h.ledger.correctBalance(to: rs(9_000), on: day("2026-12-14")))

        XCTAssertEqual(h.ledger.balance(), rs(9_000))
        let correction = h.ledger.entries.first { $0.kind == .adjustment }
        XCTAssertEqual(correction?.amount, rs(-550))
        // A correction is not spending.
        XCTAssertEqual(h.ledger.totals(in: h.december).spent, rs(450))
        XCTAssertThrowsLedgerError(try h.ledger.correctBalance(to: rs(9_000), on: day("2026-12-14")), .correctionIsZero)
    }

    func testHistoricalBalance() throws {
        var h = LedgerHarness(opening: rs(1_000))
        try h.record(.expense, rs(100), on: "2026-12-03")
        try h.record(.income, rs(500), on: "2026-12-08")

        XCTAssertEqual(h.ledger.balance(asOf: day("2026-12-02")), rs(1_000))
        XCTAssertEqual(h.ledger.balance(asOf: day("2026-12-03")), rs(900))
        XCTAssertEqual(h.ledger.balance(asOf: day("2026-12-31")), rs(1_400))

        let series = h.ledger.dailyBalances(in: DayRange(start: day("2026-12-02"), end: day("2026-12-08")))
        XCTAssertEqual(series.count, 7)
        XCTAssertEqual(series.first?.balance, rs(1_000))
        XCTAssertEqual(series.last?.balance, rs(1_400))
    }

    func testReimbursementIsSeparateFromIncome() throws {
        var h = LedgerHarness(opening: 0)
        let dinner = try h.record(.expense, rs(2_000), note: "Group dinner")
        let payback = Entry(kind: .reimbursement, amount: rs(1_500), date: day("2026-12-11"), reimbursesID: dinner.id)
        h.apply(try h.ledger.save(payback))

        let totals = h.ledger.totals(in: h.december)
        XCTAssertEqual(totals.spent, rs(2_000), "The original expense keeps its amount")
        XCTAssertEqual(totals.received, 0)
        XCTAssertEqual(totals.reimbursed, rs(1_500))
        XCTAssertEqual(totals.netSpent, rs(500))
        XCTAssertEqual(h.ledger.balance(), rs(-500))
    }
}
