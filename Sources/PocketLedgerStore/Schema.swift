import Foundation

/// Database migrations, applied in order and tracked with `PRAGMA user_version`.
///
/// Never edit a migration that has shipped. Add a new one to the end instead.
enum Schema {
    static let migrations: [String] = [
        // 1 — initial schema
        """
        CREATE TABLE settings (
            key   TEXT PRIMARY KEY NOT NULL,
            value TEXT NOT NULL
        );

        CREATE TABLE categories (
            id         TEXT PRIMARY KEY NOT NULL,
            name       TEXT NOT NULL,
            kind       TEXT NOT NULL CHECK (kind IN ('expense', 'income')),
            is_active  INTEGER NOT NULL DEFAULT 1,
            icon       TEXT NOT NULL DEFAULT 'ellipsis.circle',
            sort_order INTEGER NOT NULL DEFAULT 0
        );

        CREATE TABLE people (
            id          TEXT PRIMARY KEY NOT NULL,
            name        TEXT NOT NULL,
            note        TEXT NOT NULL DEFAULT '',
            is_archived INTEGER NOT NULL DEFAULT 0,
            created_at  REAL NOT NULL
        );

        CREATE TABLE transactions (
            id               TEXT PRIMARY KEY NOT NULL,
            type             TEXT NOT NULL CHECK (type IN (
                                 'expense', 'income', 'reimbursement', 'lend', 'borrow',
                                 'lend_repayment', 'borrow_repayment', 'opening_adjustment')),
            amount_minor     INTEGER NOT NULL CHECK (
                                 amount_minor <> 0 AND (amount_minor > 0 OR type = 'opening_adjustment')),
            date             TEXT NOT NULL,
            category_id      TEXT REFERENCES categories(id) ON DELETE RESTRICT,
            person_id        TEXT REFERENCES people(id) ON DELETE RESTRICT,
            linked_record_id TEXT REFERENCES transactions(id) ON DELETE CASCADE,
            reimburses_id    TEXT REFERENCES transactions(id) ON DELETE SET NULL,
            due_date         TEXT,
            description      TEXT NOT NULL DEFAULT '',
            status           TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'void')),
            created_at       REAL NOT NULL,
            updated_at       REAL NOT NULL,
            CHECK (type NOT IN ('lend_repayment', 'borrow_repayment') OR linked_record_id IS NOT NULL),
            CHECK (type NOT IN ('lend', 'borrow', 'lend_repayment', 'borrow_repayment') OR person_id IS NOT NULL)
        );

        CREATE INDEX transactions_by_date   ON transactions(date);
        CREATE INDEX transactions_by_link   ON transactions(linked_record_id);
        CREATE INDEX transactions_by_person ON transactions(person_id);
        """
    ]

    static var currentVersion: Int { migrations.count }

    static func migrate(_ database: SQLiteDatabase) throws {
        let version = database.userVersion
        guard version < currentVersion else { return }
        try database.transaction {
            for index in version..<currentVersion {
                try database.execute(migrations[index])
            }
            try database.setUserVersion(currentVersion)
        }
    }
}
