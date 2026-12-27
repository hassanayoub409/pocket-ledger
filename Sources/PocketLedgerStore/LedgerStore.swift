import Foundation
import PocketLedgerCore

/// Saves and loads the ledger from a local SQLite database.
///
/// The store holds no rules of its own: it persists the `ChangeSet`s the domain
/// layer produces, each inside a single transaction.
public final class LedgerStore {
    public enum StoreError: Error, LocalizedError {
        case createdByNewerVersion
        case notSetUp

        public var errorDescription: String? {
            switch self {
            case .createdByNewerVersion:
                return "Your data was saved by a newer version of Pocket Ledger. Update the app to open it."
            case .notSetUp:
                return "The ledger hasn't been set up yet."
            }
        }
    }

    private let database: SQLiteDatabase
    public let url: URL?

    /// Opens the store at `url`, or an in-memory store when `url` is nil (used by tests).
    public init(url: URL?) throws {
        if let url = url {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        }
        self.url = url
        database = try SQLiteDatabase(url: url)
        if database.userVersion > Schema.currentVersion { throw StoreError.createdByNewerVersion }
        try Schema.migrate(database)
    }

    /// `~/Library/Application Support/Pocket Ledger/ledger.sqlite`, or the folder in
    /// the `POCKET_LEDGER_DATA_DIR` environment variable when set (handy for development).
    public static func defaultURL() -> URL {
        if let override = ProcessInfo.processInfo.environment["POCKET_LEDGER_DATA_DIR"], !override.isEmpty {
            return URL(fileURLWithPath: override, isDirectory: true).appendingPathComponent("ledger.sqlite")
        }
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return support.appendingPathComponent("Pocket Ledger", isDirectory: true).appendingPathComponent("ledger.sqlite")
    }

    public var schemaVersion: Int { database.userVersion }

    // MARK: Reading

    /// The saved ledger, or nil if first-launch setup hasn't happened.
    public func load() throws -> Ledger? {
        guard let settings = try loadSettings() else { return nil }
        return Ledger(settings: settings, entries: try loadEntries(), people: try loadPeople(), categories: try loadCategories())
    }

    func loadSettings() throws -> LedgerSettings? {
        let rows = try database.query("SELECT value FROM settings WHERE key = ?", [.text(Self.settingsKey)]) { $0.text(0) }
        guard let json = rows.first, let data = json.data(using: .utf8) else { return nil }
        return try JSONDecoder().decode(LedgerSettings.self, from: data)
    }

    private func loadCategories() throws -> [LedgerCategory] {
        try database.query("SELECT id, name, kind, is_active, icon, sort_order FROM categories") { row in
            LedgerCategory(
                id: try uuid(row.text(0)),
                name: row.text(1),
                kind: CategoryKind(rawValue: row.text(2)) ?? .expense,
                isActive: row.bool(3),
                icon: row.text(4),
                sortOrder: row.int(5)
            )
        }
    }

    private func loadPeople() throws -> [Person] {
        try database.query("SELECT id, name, note, is_archived, created_at FROM people") { row in
            Person(
                id: try uuid(row.text(0)),
                name: row.text(1),
                note: row.text(2),
                isArchived: row.bool(3),
                createdAt: Date(timeIntervalSince1970: row.double(4))
            )
        }
    }

    private func loadEntries() throws -> [Entry] {
        let sql = """
            SELECT id, type, amount_minor, date, category_id, person_id, linked_record_id,
                   reimburses_id, due_date, description, status, created_at, updated_at
            FROM transactions
            """
        return try database.query(sql) { row in
            guard let kind = EntryKind(rawValue: row.text(1)) else { throw DatabaseError(message: "unknown type \(row.text(1))", code: 0) }
            guard let date = LocalDate(isoString: row.text(3)) else { throw DatabaseError(message: "bad date \(row.text(3))", code: 0) }
            return Entry(
                id: try uuid(row.text(0)),
                kind: kind,
                amount: row.int64(2),
                date: date,
                categoryID: try row.optionalText(4).map(uuid),
                personID: try row.optionalText(5).map(uuid),
                debtID: try row.optionalText(6).map(uuid),
                reimbursesID: try row.optionalText(7).map(uuid),
                dueDate: row.optionalText(8).flatMap(LocalDate.init(isoString:)),
                note: row.text(9),
                isVoid: row.text(10) == "void",
                createdAt: Date(timeIntervalSince1970: row.double(11)),
                updatedAt: Date(timeIntervalSince1970: row.double(12))
            )
        }
    }

    // MARK: Writing

    /// First-launch setup: saves settings and the starting categories.
    public func setUp(_ settings: LedgerSettings, categories: [LedgerCategory] = LedgerCategory.defaults()) throws -> Ledger {
        try database.transaction {
            try write(settings)
            for category in categories { try upsert(category) }
        }
        guard let ledger = try load() else { throw StoreError.notSetUp }
        return ledger
    }

    /// Saves every part of `changes`, or nothing if any part fails.
    public func apply(_ changes: ChangeSet) throws {
        guard !changes.isEmpty else { return }
        try database.transaction {
            // References are checked at commit, so the order of writes inside doesn't matter.
            try database.execute("PRAGMA defer_foreign_keys = ON")
            if let settings = changes.settings { try write(settings) }
            for person in changes.people { try upsert(person) }
            for category in changes.categories { try upsert(category) }
            for entry in changes.entries { try upsert(entry) }
            for id in changes.deletedEntryIDs {
                try database.run("DELETE FROM transactions WHERE id = ?", [.text(id.uuidString)])
            }
            for id in changes.deletedPersonIDs {
                try database.run("DELETE FROM people WHERE id = ?", [.text(id.uuidString)])
            }
            for id in changes.deletedCategoryIDs {
                try database.run("DELETE FROM categories WHERE id = ?", [.text(id.uuidString)])
            }
        }
    }

    /// Replaces everything with `ledger` in one transaction. Used by restore.
    public func replaceAll(with ledger: Ledger) throws {
        try database.transaction {
            try database.execute("PRAGMA defer_foreign_keys = ON")
            try deleteEverything()
            try write(ledger.settings)
            for person in ledger.people { try upsert(person) }
            for category in ledger.categories { try upsert(category) }
            for entry in ledger.entries { try upsert(entry) }
        }
    }

    /// Erases every record. The next launch shows setup again.
    public func eraseAll() throws {
        try database.transaction { try deleteEverything() }
        try? database.execute("VACUUM")
    }

    private func deleteEverything() throws {
        try database.execute("""
            DELETE FROM transactions;
            DELETE FROM people;
            DELETE FROM categories;
            DELETE FROM settings;
            """)
    }

    private static let settingsKey = "ledger_settings"

    private func write(_ settings: LedgerSettings) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let json = String(decoding: try encoder.encode(settings), as: UTF8.self)
        try database.run("""
            INSERT INTO settings (key, value) VALUES (?, ?)
            ON CONFLICT(key) DO UPDATE SET value = excluded.value
            """, [.text(Self.settingsKey), .text(json)])
    }

    private func upsert(_ person: Person) throws {
        try database.run("""
            INSERT INTO people (id, name, note, is_archived, created_at) VALUES (?, ?, ?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET
                name = excluded.name, note = excluded.note, is_archived = excluded.is_archived
            """, [
                .text(person.id.uuidString), .text(person.name), .text(person.note),
                .bool(person.isArchived), .real(person.createdAt.timeIntervalSince1970)
            ])
    }

    private func upsert(_ category: LedgerCategory) throws {
        try database.run("""
            INSERT INTO categories (id, name, kind, is_active, icon, sort_order) VALUES (?, ?, ?, ?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET
                name = excluded.name, kind = excluded.kind, is_active = excluded.is_active,
                icon = excluded.icon, sort_order = excluded.sort_order
            """, [
                .text(category.id.uuidString), .text(category.name), .text(category.kind.rawValue),
                .bool(category.isActive), .text(category.icon), .integer(Int64(category.sortOrder))
            ])
    }

    // Upserts update in place. `INSERT OR REPLACE` would delete the row first and
    // cascade-delete its repayments, so it must never be used here.
    private func upsert(_ entry: Entry) throws {
        try database.run("""
            INSERT INTO transactions (id, type, amount_minor, date, category_id, person_id, linked_record_id,
                                      reimburses_id, due_date, description, status, created_at, updated_at)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET
                type = excluded.type, amount_minor = excluded.amount_minor, date = excluded.date,
                category_id = excluded.category_id, person_id = excluded.person_id,
                linked_record_id = excluded.linked_record_id, reimburses_id = excluded.reimburses_id,
                due_date = excluded.due_date, description = excluded.description, status = excluded.status,
                updated_at = excluded.updated_at
            """, [
                .text(entry.id.uuidString), .text(entry.kind.rawValue), .integer(entry.amount), .text(entry.date.isoString),
                .optionalText(entry.categoryID?.uuidString), .optionalText(entry.personID?.uuidString),
                .optionalText(entry.debtID?.uuidString), .optionalText(entry.reimbursesID?.uuidString),
                .optionalText(entry.dueDate?.isoString), .text(entry.note), .text(entry.isVoid ? "void" : "active"),
                .real(entry.createdAt.timeIntervalSince1970), .real(entry.updatedAt.timeIntervalSince1970)
            ])
    }

    private func uuid(_ text: String) throws -> UUID {
        guard let id = UUID(uuidString: text) else { throw DatabaseError(message: "bad identifier \(text)", code: 0) }
        return id
    }
}
