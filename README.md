<p align="center">
  <img src="docs/images/overview.png" alt="Pocket Ledger overview screen" width="760">
</p>

<h1 align="center">Pocket Ledger</h1>

<p align="center">
  A friendly personal money tracker for macOS. A proper ledger underneath,<br>
  plain language on top. Your data never leaves your Mac.
</p>

---

Pocket Ledger answers four everyday questions:

1. **How much money do I have right now?**
2. **Where has my money gone?**
3. **Who owes me money, and how much?**
4. **Do I owe anyone money, and how much?**

It keeps one combined balance (cash, bank and wallets together) and you never pick an account. Recording lunch takes a few seconds. Lending money to a friend isn't counted as spending, and borrowing isn't counted as income. Everything adds up the way an accountant would expect, without accounting words.

## Features

- **One balance.** Cash, bank, Easypaisa, JazzCash: one number, calculated from what you record and never edited by hand.
- **Quick entry.** Amount first, then an optional category, note and date. <kbd>⌘N</kbd> opens it from anywhere.
- **Lending and borrowing.** Track who owes whom, with partial repayments, due dates, overdue reminders and settled history. Overpaying is blocked unless you choose to save the extra separately.
- **Money paid back.** When a friend pays you back for dinner, record it against the purchase so it doesn't inflate your income.
- **Insights.** Spending by category, money in vs. out over time, and your balance history for this week, this month, last month, this year or any dates you choose.
- **Search and filters.** Search by note, person or category. Filter by period, type, category or person.
- **Safe corrections.** Cross out an entry to stop it counting while keeping it in history, then bring it back if needed. "Correct my balance" records a difference instead of rewriting the past.
- **Your data, locally.** Stored in SQLite under `~/Library/Application Support/Pocket Ledger`. Full backup and restore, CSV export, no account, no network access, no telemetry.
- **Native and accessible.** SwiftUI, light and dark appearance, keyboard shortcuts. Direction is always shown with a sign, icon or label, never colour alone.

<p align="center">
  <img src="docs/images/add-expense.png" alt="Recording money spent" width="49%">
  <img src="docs/images/people-dark.png" alt="People screen in dark mode" width="49%">
</p>
<p align="center">
  <img src="docs/images/transactions.png" alt="Transaction history" width="49%">
  <img src="docs/images/insights-dark.png" alt="Insights in dark mode" width="49%">
</p>

## Requirements

- macOS 12 Monterey or later
- Xcode 14 or later (Swift 5.7) to build

There are no third-party dependencies.

## Getting started

```bash
git clone https://github.com/hassanayoub409/pocket-ledger.git
cd pocket-ledger

# Run the test suite
swift test

# Build and launch a development copy
swift run PocketLedger

# Build a release app bundle into ./dist
scripts/build-app.sh
open "dist/Pocket Ledger.app"
```

To install, drag `dist/Pocket Ledger.app` into `/Applications`. The bundle is ad-hoc signed, which is enough to run it on the Mac that built it.

You can also open `Package.swift` in Xcode and run the `PocketLedger` scheme.

### Keeping development data separate

Set `POCKET_LEDGER_DATA_DIR` to use a different data folder, so experiments never touch your real ledger:

```bash
POCKET_LEDGER_DATA_DIR=/tmp/pocket-ledger-dev swift run PocketLedger
```

In debug builds, `POCKET_LEDGER_SCREEN` opens a screen directly (`overview`, `transactions`, `people`, `insights`, `settings`, or `sheet-expense`), which is useful for screenshots.

## Keyboard shortcuts

| Action | Shortcut |
|---|---|
| Money spent | <kbd>⌘N</kbd> |
| Money received | <kbd>⇧⌘N</kbd> |
| Lend money | <kbd>⌘L</kbd> |
| Borrow money | <kbd>⌘B</kbd> |
| Record a repayment | <kbd>⇧⌘R</kbd> |
| Back up | <kbd>⇧⌘S</kbd> |
| Export CSV | <kbd>⇧⌘E</kbd> |
| Overview / Transactions / People / Insights / Settings | <kbd>⌘1</kbd> – <kbd>⌘5</kbd> |
| Save a form / Cancel | <kbd>Return</kbd> / <kbd>Esc</kbd> |

## How the money works

Every figure comes from one place: the `Ledger` type in `PocketLedgerCore`.

```
Available balance = opening balance
                  + income + money paid back to you + borrowed + repayments received
                  − spending − lent − repayments made
                  ± balance corrections
```

- Amounts are stored as whole numbers of the smallest unit (paisa, cents), never as floating point.
- A loan's outstanding amount is always *derived* from its repayments and never stored separately.
- Crossed-out entries stay in history but count toward nothing.
- The currency locks once you record money, so amounts can never be silently reinterpreted.

The full rules are in the [software requirements specification](docs/SRS.md). How the code is organised is in [ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Project layout

```
Sources/
  PocketLedgerCore/    Domain: money, entries, balance rules, validation, reports
  PocketLedgerStore/   SQLite persistence, migrations, backup/restore, CSV
  PocketLedger/        SwiftUI app: screens, sheets, theme, components
Tests/
  PocketLedgerCoreTests/   Balance, lending, reporting and validation rules
  PocketLedgerStoreTests/  Database, migration, backup and CSV integration tests
scripts/
  build-app.sh         Builds the release .app bundle
  make-icon.swift      Regenerates Resources/AppIcon.icns
docs/
  SRS.md               Requirements
  ARCHITECTURE.md      Design notes
```

## Privacy

Pocket Ledger makes no network requests. Your ledger is a single SQLite file in your user Library folder, protected by your macOS account. Backups are plain JSON files that you choose where to save.
