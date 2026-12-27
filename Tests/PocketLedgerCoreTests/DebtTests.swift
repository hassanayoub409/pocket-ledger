import PocketLedgerCore
import XCTest

/// Lending, borrowing and repayment rules (SRS §3.2–3.3, FR-10 – FR-20, §9).
final class DebtTests: XCTestCase {
    func testPartialRepaymentReceived() throws {
        var h = LedgerHarness(opening: rs(10_000))
        let loan = try h.debt(.lend, rs(1_000), with: "Ali")
        try h.repay(loan, rs(400))

        XCTAssertEqual(h.ledger.balance(), rs(9_400))
        let summary = h.ledger.debtSummary(loan.id)!
        XCTAssertEqual(summary.outstanding, rs(600))
        XCTAssertEqual(summary.state, .open)
        XCTAssertEqual(h.ledger.totals(in: h.december).received, 0, "A repayment is not income")
    }

    func testPartialRepaymentMade() throws {
        var h = LedgerHarness(opening: rs(5_000))
        let borrowed = try h.debt(.borrow, rs(2_000), with: "Sara")
        try h.repay(borrowed, rs(500))

        XCTAssertEqual(h.ledger.balance(), rs(6_500))
        XCTAssertEqual(h.ledger.debtSummary(borrowed.id)?.outstanding, rs(1_500))
        XCTAssertEqual(h.ledger.totals(in: h.december).spent, 0, "A repayment is not an expense")
    }

    func testFullRepaymentSettlesTheRecordButKeepsIt() throws {
        var h = LedgerHarness()
        let loan = try h.debt(.lend, rs(1_000), with: "Ali")
        try h.repay(loan, rs(400))
        try h.repay(loan, rs(600))

        let summary = h.ledger.debtSummary(loan.id)!
        XCTAssertEqual(summary.state, .settled)
        XCTAssertEqual(summary.outstanding, 0)
        XCTAssertTrue(h.ledger.openDebts().isEmpty)
        XCTAssertEqual(h.ledger.debts().count, 1, "Settled records stay in history")
    }

    func testOverpaymentIsPreventedByDefault() throws {
        var h = LedgerHarness()
        let loan = try h.debt(.lend, rs(1_000), with: "Ali")

        XCTAssertThrowsLedgerError(try h.ledger.repay(debtID: loan.id, amount: rs(1_200), date: day("2026-12-12")),
                                   .repaymentExceedsOutstanding(outstanding: rs(1_000)))
        XCTAssertThrowsLedgerError(try h.ledger.repay(debtID: loan.id, amount: 0, date: day("2026-12-12")), .amountNotPositive)
    }

    func testExcessCanBeRecordedSeparatelyWhenAskedFor() throws {
        var h = LedgerHarness()
        let loan = try h.debt(.lend, rs(1_000), with: "Ali")
        try h.repay(loan, rs(1_200), splitExcess: true)

        XCTAssertEqual(h.ledger.debtSummary(loan.id)?.state, .settled)
        XCTAssertEqual(h.ledger.totals(in: h.december).received, rs(200))
        XCTAssertEqual(h.ledger.balance(), rs(200))
    }

    func testRepaymentOfSettledRecordIsRejected() throws {
        var h = LedgerHarness()
        let loan = try h.debt(.lend, rs(500), with: "Ali")
        try h.repay(loan, rs(500))
        XCTAssertThrowsLedgerError(try h.ledger.repay(debtID: loan.id, amount: rs(1), date: day("2026-12-13")), .nothingOutstanding)
    }

    func testRepaymentCannotPredateTheLoan() throws {
        var h = LedgerHarness()
        let loan = try h.debt(.lend, rs(500), with: "Ali", on: "2026-12-05")
        XCTAssertThrowsLedgerError(try h.ledger.repay(debtID: loan.id, amount: rs(100), date: day("2026-12-01")),
                                   .repaymentBeforeDebt(day("2026-12-05")))
    }

    func testMultipleRecordsForOnePerson() throws {
        var h = LedgerHarness()
        let first = try h.debt(.lend, rs(1_000), with: "Ali")
        try h.debt(.lend, rs(300), with: " ali ")
        try h.repay(first, rs(1_000))

        XCTAssertEqual(h.ledger.people.count, 1, "Names match regardless of case and spacing")
        let ali = h.ledger.personSummaries().first!
        XCTAssertEqual(ali.records.count, 2)
        XCTAssertEqual(ali.owesYou, rs(300))
        XCTAssertEqual(ali.settledRecords.count, 1)
    }

    func testPersonWhoBothOwesAndIsOwed() throws {
        var h = LedgerHarness()
        try h.debt(.lend, rs(1_000), with: "Ali")
        try h.debt(.borrow, rs(400), with: "Ali")

        let ali = h.ledger.personSummaries().first!
        XCTAssertEqual(ali.owesYou, rs(1_000))
        XCTAssertEqual(ali.youOwe, rs(400))
        XCTAssertEqual(h.ledger.owedToYou, rs(1_000))
        XCTAssertEqual(h.ledger.youOwe, rs(400))
    }

    func testLoanAmountCannotDropBelowWhatWasRepaid() throws {
        var h = LedgerHarness()
        var loan = try h.debt(.lend, rs(1_000), with: "Ali")
        try h.repay(loan, rs(700))

        loan.amount = rs(500)
        XCTAssertThrowsLedgerError(try h.ledger.save(loan), .amountBelowRepaid(repaid: rs(700)))

        loan.amount = rs(700)
        h.apply(try h.ledger.save(loan))
        XCTAssertEqual(h.ledger.debtSummary(loan.id)?.state, .settled)
    }

    func testLoanWithRepaymentsCannotSwitchDirection() throws {
        var h = LedgerHarness()
        var loan = try h.debt(.lend, rs(1_000), with: "Ali")
        try h.repay(loan, rs(100))
        loan.kind = .borrow
        XCTAssertThrowsLedgerError(try h.ledger.save(loan), .cannotChangeDebtWithRepayments)
    }

    func testCancellingALoanCancelsItsRepaymentsAndRestoreBringsThemBack() throws {
        var h = LedgerHarness(opening: rs(5_000))
        let loan = try h.debt(.lend, rs(1_000), with: "Ali")
        try h.repay(loan, rs(400))

        h.apply(try h.ledger.void(loan.id))
        XCTAssertEqual(h.ledger.balance(), rs(5_000))
        XCTAssertEqual(h.ledger.owedToYou, 0)
        XCTAssertEqual(h.ledger.debtSummary(loan.id)?.state, .cancelled)

        h.apply(try h.ledger.restore(loan.id))
        XCTAssertEqual(h.ledger.balance(), rs(4_400))
        XCTAssertEqual(h.ledger.owedToYou, rs(600))
    }

    func testRepaymentOnCancelledLoanIsRejected() throws {
        var h = LedgerHarness()
        let loan = try h.debt(.lend, rs(1_000), with: "Ali")
        h.apply(try h.ledger.void(loan.id))
        XCTAssertThrowsLedgerError(try h.ledger.repay(debtID: loan.id, amount: rs(100), date: day("2026-12-12")), .debtCancelled)
    }

    func testDeletingALoanDeletesItsRepayments() throws {
        var h = LedgerHarness(opening: rs(5_000))
        let loan = try h.debt(.lend, rs(1_000), with: "Ali")
        try h.repay(loan, rs(400))

        h.apply(try h.ledger.delete(loan.id))
        XCTAssertTrue(h.ledger.entries.isEmpty)
        XCTAssertEqual(h.ledger.balance(), rs(5_000))
    }

    func testPeopleWithHistoryCannotBeDeleted() throws {
        var h = LedgerHarness()
        let loan = try h.debt(.lend, rs(1_000), with: "Ali")
        XCTAssertThrowsLedgerError(try h.ledger.deletePerson(loan.personID!), .personHasHistory)
    }

    func testDueDates() throws {
        var h = LedgerHarness()
        let overdue = try h.debt(.lend, rs(100), with: "Ali", on: "2026-12-01", due: "2026-12-10")
        try h.debt(.borrow, rs(100), with: "Sara", on: "2026-12-01", due: "2027-03-01")

        let soon = h.ledger.dueSoon(within: 7, today: day("2026-12-15"))
        XCTAssertEqual(soon.map(\.id), [overdue.id])
        XCTAssertEqual(soon.first?.daysUntilDue, -5)
        XCTAssertTrue(soon.first!.isOverdue)

        let badDue = Entry(kind: .lend, amount: rs(1), date: day("2026-12-10"), personID: overdue.personID, dueDate: day("2026-12-09"))
        XCTAssertThrowsLedgerError(try h.ledger.save(badDue), .dueBeforeDate)
    }

    func testLendingRequiresAPerson() {
        let h = LedgerHarness()
        XCTAssertThrowsLedgerError(try h.ledger.save(Entry(kind: .lend, amount: rs(10), date: day("2026-12-10"))), .personRequired)
        XCTAssertThrowsLedgerError(try h.ledger.resolvePerson(named: "   "), .personRequired)
    }
}
