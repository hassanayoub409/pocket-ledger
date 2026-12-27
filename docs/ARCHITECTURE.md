# Architecture

Pocket Ledger is a Swift package with three modules. Dependencies point one way:

```
PocketLedger (SwiftUI app)
   ├── PocketLedgerStore (SQLite, backup, CSV)
   │      └── PocketLedgerCore
   └── PocketLedgerCore (domain rules)
```

## PocketLedgerCore: the rules

Pure Swift with no UI and no I/O, so every rule is unit-tested.

| File | Responsibility |
|---|---|
| `LocalDate.swift` | Calendar days without time zones (`2026-12-26`). Entries happen on a day, not at an instant. |
| `Currency.swift` | Currency codes, symbols and ISO 4217 minor units. |
| `Money.swift` | `MoneyFormatter` (integer minor units → `Rs 1,250.50`) and `AmountParser` (user text → minor units). |
| `Models.swift` | `Entry`, `EntryKind`, `Person`, `LedgerCategory`, `LedgerSettings`. |
| `Ledger.swift` | An immutable snapshot plus every derived figure: balance, period totals, category breakdowns, trends, debts, people, search. |
| `LedgerRules.swift` | Validation and editing. Each user action returns a `ChangeSet` describing exactly what to write. |
| `Period.swift` | This week / this month / last month / this year / custom. |

### One entry type, debts derived

Every money movement is an `Entry`. A lending or borrowing entry *is* the debt record. Repayments point at it through `debtID`, and a debt's outstanding amount, settled status and overdue state are calculated from those repayments, never stored. With no second copy of the numbers, they can't drift apart.

### Changes are planned, then saved

Screens never write to the database directly:

```
UI action ──▶ ledger.save(entry) / repay / void / restore / delete
                 │  (validates against the current snapshot)
                 ▼
             ChangeSet ──▶ LedgerStore.apply (one SQL transaction) ──▶ reload snapshot
```

Multi-record operations come out of the domain layer as a single `ChangeSet` and are saved atomically. Examples are crossing out a loan together with its repayments, or saving a repayment plus a separate "extra" entry. `Ledger.applying(_:)` applies a `ChangeSet` in memory, which is what the tests use.

### Crossing out vs. deleting

Crossing out (void) is the default, reversible way to undo something. Deleting is permanent and asks first. Deleting a loan that has repayments explicitly offers crossing out instead.

## PocketLedgerStore: persistence

- `SQLiteDatabase` is a small wrapper over the system `libsqlite3`, using prepared statements and bound parameters only.
- `Schema` holds ordered migrations tracked with `PRAGMA user_version`. Add new migrations to the end and never edit shipped ones.
- `LedgerStore` loads snapshots and applies `ChangeSet`s. Writes are upserts (`INSERT … ON CONFLICT DO UPDATE`). `INSERT OR REPLACE` is avoided because it would cascade-delete repayments.
- The database uses WAL journaling, foreign keys and `CHECK` constraints, so invalid rows are rejected even if a bug slipped past the domain layer.
- `Backup` is a versioned JSON format, integrity-checked before a restore replaces anything.
- `CSVExporter` produces RFC 4180 CSV, guarding against spreadsheet formula injection.

Data lives at `~/Library/Application Support/Pocket Ledger/ledger.sqlite`. `POCKET_LEDGER_DATA_DIR` overrides it for development.

## PocketLedger: the app

- `AppModel` owns the store and the current `Ledger` snapshot. Its `commit` method is the only write path. It also manages navigation, sheets and confirmations.
- `Display` formats money and dates according to the user's settings.
- `Theme/` holds the colour tokens (`Palette`) and type scale (`Typography`). Every colour comes from `Palette`, defined for light and dark.
- `Components/` holds cards, buttons, form fields and entry rows.
- `Screens/` has one folder per sidebar destination. `Sheets/` holds the forms.
- Charts are drawn with SwiftUI shapes because Swift Charts requires macOS 13.

### Design language

A pocket notebook: warm paper surfaces, dark ink, and one bookbinding-green accent. Screen titles use New York, the system serif. Everything else, including figures, uses SF Pro. Money in is ocean blue and money out is rust. That pair was checked for colour-vision deficiency separation, and direction is always repeated with a sign, an icon or a label.

## Testing

```bash
swift test
```

- `PocketLedgerCoreTests`: the acceptance examples from SRS §7 and §12, plus balance per entry kind, partial and full repayments, multiple loans per person, cancelled entries, edits, date ranges, category totals, negative balances and corrections.
- `PocketLedgerStoreTests`: real SQLite files covering save and load, repayment links, cascade rules, constraint enforcement, migrations, backup round trips and CSV output.
