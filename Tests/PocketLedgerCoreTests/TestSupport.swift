import Foundation
import PocketLedgerCore
import XCTest

/// Rupees → paisa, so tests read like the specification's examples.
func rs(_ rupees: Int64) -> Int64 { rupees * 100 }

let pkr = CurrencyCatalog.currency(code: "PKR")

func day(_ iso: String) -> LocalDate { LocalDate(isoString: iso)! }

/// A small harness that applies changes the same way the app does.
struct LedgerHarness {
    var ledger: Ledger
    let today = day("2026-12-15")

    init(opening: Int64 = 0, start: LocalDate = day("2026-12-01")) {
        let settings = LedgerSettings(currency: pkr, openingBalance: opening, startDate: start, firstWeekday: 2)
        ledger = Ledger(settings: settings, categories: LedgerCategory.defaults())
    }

    func category(_ name: String, _ kind: CategoryKind = .expense) -> LedgerCategory {
        ledger.categories.first { $0.name == name && $0.kind == kind }!
    }

    @discardableResult
    mutating func record(_ kind: EntryKind, _ amount: Int64, on date: String = "2026-12-10",
                         category: String? = nil, note: String = "") throws -> Entry {
        let categoryID = category.map { self.category($0, kind == .income ? .income : .expense).id }
        let entry = Entry(kind: kind, amount: amount, date: day(date), categoryID: categoryID, note: note)
        try apply(ledger.save(entry))
        return ledger.entry(entry.id)!
    }

    @discardableResult
    mutating func debt(_ kind: EntryKind, _ amount: Int64, with name: String, on date: String = "2026-12-05",
                       due: String? = nil) throws -> Entry {
        let resolved = try ledger.resolvePerson(named: name)
        apply(resolved.changes)
        let entry = Entry(kind: kind, amount: amount, date: day(date), personID: resolved.person.id, dueDate: due.map(day))
        try apply(ledger.save(entry))
        return ledger.entry(entry.id)!
    }

    @discardableResult
    mutating func repay(_ debt: Entry, _ amount: Int64, on date: String = "2026-12-12", splitExcess: Bool = false) throws -> ChangeSet {
        let changes = try ledger.repay(debtID: debt.id, amount: amount, date: day(date), splitExcess: splitExcess)
        apply(changes)
        return changes
    }

    mutating func apply(_ changes: ChangeSet) {
        ledger = ledger.applying(changes)
    }

    var december: DayRange { DayRange(start: day("2026-12-01"), end: day("2026-12-31")) }
}

func XCTAssertThrowsLedgerError<T>(_ expression: @autoclosure () throws -> T, _ expected: LedgerError,
                                   file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertThrowsError(try expression(), file: file, line: line) { error in
        XCTAssertEqual(error as? LedgerError, expected, file: file, line: line)
    }
}
