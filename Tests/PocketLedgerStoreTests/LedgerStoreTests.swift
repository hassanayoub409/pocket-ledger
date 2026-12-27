import Foundation
import PocketLedgerCore
@testable import PocketLedgerStore
import XCTest

/// Integration tests against a real SQLite file (SRS §12.2).
final class LedgerStoreTests: XCTestCase {
    private var folder: URL!
    private let pkr = CurrencyCatalog.currency(code: "PKR")

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("PocketLedgerTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: folder)
    }

    private var databaseURL: URL { folder.appendingPathComponent("ledger.sqlite") }

    private func makeStore() throws -> LedgerStore { try LedgerStore(url: databaseURL) }

    private func setUpLedger(_ store: LedgerStore, opening: Int64 = 1_000_000) throws -> Ledger {
        try store.setUp(LedgerSettings(currency: pkr, openingBalance: opening, startDate: LocalDate(isoString: "2026-12-01")!))
    }

    /// Records a loan with a repayment and an expense; returns the ledger as loaded back from disk.
    private func populate(_ store: LedgerStore) throws -> Ledger {
        var ledger = try setUpLedger(store)
        let food = ledger.categories(for: .expense).first { $0.name == "Food" }!

        func commit(_ changes: ChangeSet) throws {
            try store.apply(changes)
            ledger = try store.load()!
        }

        try commit(ledger.save(Entry(kind: .expense, amount: 45_000, date: LocalDate(isoString: "2026-12-10")!,
                                     categoryID: food.id, note: "Lunch, with \"friends\"")))
        let ali = try ledger.resolvePerson(named: "Ali")
        try commit(ali.changes)
        let loan = Entry(kind: .lend, amount: 100_000, date: LocalDate(isoString: "2026-12-05")!, personID: ali.person.id)
        try commit(ledger.save(loan))
        try commit(ledger.repay(debtID: loan.id, amount: 40_000, date: LocalDate(isoString: "2026-12-12")!))
        return ledger
    }

    func testFreshInstallIsNotSetUp() throws {
        let store = try makeStore()
        XCTAssertNil(try store.load())
        XCTAssertEqual(store.schemaVersion, Schema.currentVersion)
    }

    func testSettingsAndOpeningBalancePersistAcrossLaunches() throws {
        _ = try setUpLedger(try makeStore(), opening: 250_000)

        let reopened = try makeStore().load()
        XCTAssertEqual(reopened?.settings.currency.code, "PKR")
        XCTAssertEqual(reopened?.settings.openingBalance, 250_000)
        XCTAssertEqual(reopened?.categories.count, LedgerCategory.defaults().count)
    }

    func testEntriesAreSavedAndRetrieved() throws {
        let saved = try populate(try makeStore())
        let loaded = try makeStore().load()!

        XCTAssertEqual(Set(loaded.entries), Set(saved.entries))
        XCTAssertEqual(loaded.balance(), 1_000_000 - 45_000 - 100_000 + 40_000)
        XCTAssertEqual(loaded.owedToYou, 60_000)
    }

    func testRepaymentLinksSurviveReload() throws {
        _ = try populate(try makeStore())
        let loaded = try makeStore().load()!
        let repayment = loaded.entries.first { $0.kind == .repaymentReceived }!
        let loan = loaded.entry(repayment.debtID)
        XCTAssertEqual(loan?.kind, .lend)
        XCTAssertEqual(loaded.repayments(of: loan!.id).map(\.id), [repayment.id])
    }

    func testDeletingALoanCascadesInTheDatabase() throws {
        let store = try makeStore()
        let ledger = try populate(store)
        let loan = ledger.entries.first { $0.kind == .lend }!
        try store.apply(ledger.delete(loan.id))

        XCTAssertEqual(try store.load()!.entries.map(\.kind), [.expense])
    }

    func testDatabaseRejectsInvalidRows() throws {
        let store = try makeStore()
        _ = try setUpLedger(store)
        // A repayment pointing at nothing must fail at the database level too.
        let orphan = Entry(kind: .repaymentReceived, amount: 100, date: LocalDate(isoString: "2026-12-01")!,
                           personID: UUID(), debtID: UUID())
        XCTAssertThrowsError(try store.apply(ChangeSet(entries: [orphan])))
        XCTAssertTrue(try store.load()!.entries.isEmpty, "A failed change leaves nothing behind")
    }

    func testMigrationsKeepExistingData() throws {
        _ = try populate(try makeStore())
        // Re-running migrations on an up-to-date database must be a no-op.
        let reopened = try makeStore()
        XCTAssertEqual(reopened.schemaVersion, Schema.currentVersion)
        XCTAssertEqual(try reopened.load()?.entries.count, 3)
    }

    func testBackupAndRestoreRoundTrip() throws {
        let store = try makeStore()
        let original = try populate(store)
        let backup = try store.makeBackup()

        try store.eraseAll()
        XCTAssertNil(try store.load())

        let restored = try store.restore(from: backup)
        XCTAssertEqual(Set(restored.entries), Set(original.entries))
        XCTAssertEqual(Set(restored.people), Set(original.people))
        XCTAssertEqual(Set(restored.categories), Set(original.categories))
        XCTAssertEqual(restored.settings, original.settings)
    }

    func testRestoreReplacesRatherThanDuplicates() throws {
        let store = try makeStore()
        _ = try populate(store)
        let backup = try store.makeBackup()

        let restored = try store.restore(from: backup)
        XCTAssertEqual(restored.entries.count, 3)
    }

    func testRestoreRejectsForeignAndDamagedFiles() throws {
        let store = try makeStore()
        let ledger = try populate(store)

        XCTAssertThrowsError(try store.restore(from: Data("{\"hello\":1}".utf8))) { error in
            XCTAssertEqual(error as? Backup.BackupError, .notABackup)
        }

        var damaged = Backup(ledger: ledger)
        damaged.people = []
        XCTAssertThrowsError(try store.restore(from: damaged.encoded()))
        XCTAssertEqual(try store.load()?.entries.count, 3, "A rejected backup leaves current data untouched")
    }

    func testCSVExportReflectsStoredRecords() throws {
        let ledger = try populate(try makeStore())
        let csv = CSVExporter.csv(for: ledger)
        let lines = csv.components(separatedBy: "\r\n").filter { !$0.isEmpty }

        XCTAssertEqual(lines.count, 4)
        XCTAssertEqual(lines[0], CSVExporter.header.joined(separator: ","))
        XCTAssertTrue(lines[1].hasPrefix("2026-12-05,Lent,Lent to Ali,,Ali,1000.00,-1000.00,PKR,Active"))
        XCTAssertTrue(lines.contains { $0.contains("\"Lunch, with \"\"friends\"\"\",Food,,450.00,-450.00") })
    }

    func testCSVEscapesFormulas() {
        XCTAssertEqual(CSVExporter.escape("=SUM(A1)"), "'=SUM(A1)")
        XCTAssertEqual(CSVExporter.escape("-450.00"), "-450.00")
    }

    func testEraseAll() throws {
        let store = try makeStore()
        _ = try populate(store)
        try store.eraseAll()
        XCTAssertNil(try makeStore().load())
    }
}
