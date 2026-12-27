# Software Requirements Specification (SRS)
## Personal Money Tracker for macOS

**Working title:** Pocket Ledger  
**Document version:** 1.0  
**Status:** Initial development specification  
**Target platform:** macOS  
**Primary user:** An individual who wants to record everyday spending and money received without dealing with accounting complexity.

---

## 1. Introduction

### 1.1 Purpose

This document defines the requirements for a lightweight macOS application that helps an individual understand where their money goes and how much money they currently have.

The application is intended for manual, personal use. The user enters transactions themselves; the application does not need to connect to banks, wallets, payment services, or other applications.

The system must support:

- Recording everyday expenses.
- Recording money received.
- Tracking money lent to other people and repayments.
- Tracking money borrowed from other people and repayments.
- Showing one combined available-money balance.
- Reviewing transaction history and spending summaries.

The product is deliberately not a full accounting package. It should avoid accounting terminology, complicated setup, mandatory budgets, account reconciliation, and unnecessary financial-management features.

### 1.2 Product vision

The application should answer four everyday questions:

1. **How much money do I have right now?**
2. **Where has my money gone?**
3. **Who owes me money, and how much?**
4. **Do I owe anyone money, and how much?**

The user should be able to record a normal transaction in a few seconds.

### 1.3 Scope

The first release is a single-user, offline-capable macOS application.

Included in scope:

- Manual transaction entry and editing.
- One combined balance.
- Expense and income categories.
- Lending and borrowing records.
- Partial and full repayments.
- Transaction history, filtering, and search.
- Basic summaries and charts.
- Local data persistence.
- Backup and restore.

Excluded from the initial release:

- Bank or wallet integrations.
- Multiple independently managed account balances.
- Automatic receipt scanning or OCR.
- Shared household finances.
- Multi-user collaboration.
- Investment, tax, invoicing, or business accounting.
- Cloud accounts and mandatory sign-in.
- Automatic currency conversion.
- Complex budgeting and forecasting.

### 1.4 Important product decision: one combined balance

The user does not need to distinguish cash, bank accounts, Easypaisa, JazzCash, or other sources.

The application therefore maintains **one combined available-money balance**. The user records the amount of a transaction, not the account from which it came.

For example, if the user has Rs. 2,000 in cash and Rs. 8,000 in a bank account, the application simply shows Rs. 10,000. It does not need to know the split.

Transfers between the user's own sources are outside the application's model. They do not change the combined total and should not need to be recorded.

---

## 2. Users and usage context

### 2.1 Primary user

A person who:

- Makes frequent small purchases such as food, transport fares, groceries, and subscriptions.
- Sometimes lends money to friends or receives money back later.
- May borrow money and repay it.
- Wants to understand their current available money.
- Prefers manually entering transactions over connecting financial accounts.
- Does not necessarily understand accounting concepts.

### 2.2 Typical usage scenarios

**Scenario A — Recording an expense**

The user buys lunch for Rs. 450. They open the application, select Add Expense, enter 450, optionally choose Food, and save. The available balance decreases by Rs. 450.

**Scenario B — Lending money**

The user lends a friend Rs. 1,000. They record a loan to that person. Available money decreases by Rs. 1,000, and the amount owed to the user increases by Rs. 1,000.

**Scenario C — Receiving a partial repayment**

The friend returns Rs. 400. The user records a repayment against the existing loan. Available money increases by Rs. 400, and the outstanding amount falls to Rs. 600.

**Scenario D — Receiving ordinary income**

The user receives Rs. 5,000 as an allowance. They record income. Available money increases by Rs. 5,000.

**Scenario E — Borrowing money**

The user borrows Rs. 2,000 from a friend. Available money increases by Rs. 2,000, while the amount the user owes increases by Rs. 2,000. This must not be treated as income.

**Scenario F — Reviewing spending**

At the end of the month, the user reviews total expenses and sees how much was spent on food, transport, entertainment, and other categories.

---

## 3. Terminology and financial rules

The application must use plain language in the interface. The following terms define the underlying behaviour.

| Term | Meaning |
|---|---|
| Available balance | The combined amount of money the user currently has available, according to recorded transactions. |
| Expense | Money paid for something and not expected to be returned. |
| Income | Money received that is not repayment of a loan or reimbursement. |
| Money lent | Money given to another person that the user expects to receive back. |
| Money borrowed | Money received from another person that the user is expected to return. |
| Repayment received | Money returned to the user against a loan they previously gave. |
| Repayment made | Money the user returns against an amount they previously borrowed. |
| Outstanding amount | The remaining amount that has not yet been repaid. |
| Reimbursement | Money received to compensate the user for an expense they previously paid. |

### 3.1 Balance calculation

The available balance is calculated as:

`Opening balance + income - expenses - money lent + money borrowed + repayments received - repayments made`

The application should calculate the balance from the transaction ledger rather than relying on a manually edited balance field.

The opening balance is the amount the user already has when they begin using the application. It is entered during setup and can later be corrected through a clearly labelled opening-balance adjustment.

### 3.2 Lending is not an expense

When the user lends Rs. 1,000:

- Available balance decreases by Rs. 1,000.
- Money owed to the user increases by Rs. 1,000.
- Spending totals do not increase.

When Rs. 400 is repaid:

- Available balance increases by Rs. 400.
- Outstanding lending decreases by Rs. 400.
- Income totals do not increase.

### 3.3 Borrowing is not income

When the user borrows Rs. 2,000:

- Available balance increases by Rs. 2,000.
- Money the user owes increases by Rs. 2,000.
- Income totals do not increase.

When the user repays Rs. 500:

- Available balance decreases by Rs. 500.
- Outstanding borrowing decreases by Rs. 500.
- Expense totals do not increase.

### 3.4 Reimbursements

A reimbursement is money received to compensate for a previously recorded expense. It should be recorded as a reimbursement, not ordinary income.

For the initial release, a reimbursement may be entered as a standalone incoming transaction with an optional link to the original expense. The linked expense's historical amount must remain unchanged; the reimbursement is displayed separately and can be used to calculate net spending.

### 3.5 Negative balances

The application must allow a negative available balance. This may happen if the user enters an opening balance that is too low or records spending that exceeds the recorded funds. The interface should display the negative value clearly rather than silently preventing the transaction.

---

## 4. Functional requirements

Requirements are identified using `FR-XX`.

### 4.1 First launch and setup

**FR-01 — Initial setup**

On first launch, the application shall ask the user to:

- Choose a currency.
- Enter their current combined available balance (opening balance).
- Optionally choose a starting date.

The user must be able to skip the opening balance and begin at zero.

**FR-02 — Currency**

The application shall support a user-selected currency, including PKR. The selected currency shall be used consistently throughout the interface.

The first release shall use one currency per ledger. Multi-currency conversion is out of scope.

**FR-03 — No account registration**

The user shall not need to create an account, provide an email address, or sign in to use the application.

### 4.2 Dashboard

**FR-04 — Combined available balance**

The home screen shall prominently display the current available balance.

**FR-05 — Summary information**

The dashboard shall show, at minimum:

- Total expenses for the current month.
- Total income for the current month.
- Amount currently owed to the user.
- Amount the user currently owes others.

These values must be visually distinguishable. Lending and borrowing must not be included in ordinary income or expense totals.

**FR-06 — Recent activity**

The dashboard shall display a short list of recent transactions, newest first.

**FR-07 — Quick actions**

The dashboard shall provide direct actions for:

- Add expense.
- Add income.
- Lend money.
- Record borrowed money.

Repayments should be accessible from the relevant person's outstanding balance and from a general transaction action.

### 4.3 Transaction entry

**FR-08 — Add expense**

The user shall be able to record an expense with:

- Amount (required).
- Date (defaults to today).
- Category (optional, with a sensible default or ability to leave uncategorised).
- Description or note (optional).

Saving an expense shall reduce the available balance.

**FR-09 — Add income**

The user shall be able to record income with:

- Amount (required).
- Date (defaults to today).
- Category (optional).
- Description or note (optional).

Saving income shall increase the available balance.

**FR-10 — Add lending record**

The user shall be able to record money lent with:

- Person's name or label (required).
- Amount (required).
- Date (defaults to today).
- Optional due date.
- Optional note.

Saving a lending record shall reduce available money and create an outstanding amount associated with that person.

**FR-11 — Add borrowing record**

The user shall be able to record money borrowed with:

- Person's name or label (required).
- Amount (required).
- Date (defaults to today).
- Optional due date.
- Optional note.

Saving a borrowing record shall increase available money and create an amount owed by the user.

**FR-12 — Repayments**

The user shall be able to record full or partial repayments against an existing lending or borrowing record.

The user must be able to specify:

- Amount being repaid (required).
- Date (defaults to today).
- Optional note.

The system shall update the outstanding amount and available balance.

**FR-13 — Repayment validation**

A repayment must be greater than zero and cannot exceed the outstanding amount, unless the user explicitly chooses to record the excess as a separate transaction. The default behaviour shall prevent accidental overpayment.

**FR-14 — Transaction editing**

The user shall be able to edit a transaction's amount, date, category, description, and other applicable fields.

Editing a transaction shall automatically update all derived balances and summaries.

**FR-15 — Transaction deletion**

The user shall be able to delete a transaction after a confirmation step. Deleting a lending/borrowing record with repayments must either:
- Delete the complete linked record and its repayments after an explicit warning; or
- Offer a safe cancellation/reversal workflow.

The implementation should prefer a reversible void/cancel operation over destructive deletion for linked financial records.

**FR-16 — Validation**

The application shall reject zero or negative transaction amounts. It shall validate required fields and show understandable error messages.

### 4.4 People and outstanding money

**FR-17 — People list**

The application shall provide a screen listing people with whom the user has outstanding lending or borrowing records.

**FR-18 — Person details**

Selecting a person shall show:

- Total amount lent and still owed by the person.
- Total amount borrowed from the person and still owed by the user.
- Related records and repayment history.
- Dates and optional due dates.

A person may appear as both someone who owes the user and someone the user owes.

**FR-19 — Multiple records per person**

The user shall be able to create multiple separate lending or borrowing records for the same person. The application shall show both individual records and the combined outstanding amount.

**FR-20 — Settled records**

When a record has been fully repaid, it shall be marked as settled and remain available in history. It should not appear in the default outstanding list.

**FR-21 — Reminders**

The first release may display overdue or approaching due dates inside the application. System notifications and scheduled reminders are optional future enhancements.

### 4.5 Categories and analysis

**FR-22 — Default categories**

The application shall provide a small, editable set of default categories.

Suggested expense categories:

- Food
- Transport
- Groceries
- Education
- Entertainment
- Shopping
- Bills
- Health
- Other

Suggested income categories:

- Allowance
- Salary / work
- Gift
- Refund
- Other

**FR-23 — Custom categories**

The user shall be able to add, rename, and deactivate categories. Deactivating a category must not remove it from historical transactions.

**FR-24 — Spending summary**

The application shall provide summaries for selectable periods, including:

- This week.
- This month.
- Previous month.
- This year.
- Custom date range.

**FR-25 — Category breakdown**

The application shall show spending by category for the selected period, using a chart and/or ranked list.

**FR-26 — Income and expense trends**

The application shall show total income and expenses over time. Lending, borrowing, and repayments must be excluded from ordinary income and expense charts.

**FR-27 — Search and filtering**

The user shall be able to search transactions by description or person and filter by:

- Date range.
- Transaction type.
- Category.
- Person, where relevant.

### 4.6 Data management

**FR-28 — Local persistence**

All core application data shall be stored locally on the Mac. The application must work without an internet connection.

**FR-29 — Automatic saving**

A successfully saved transaction shall persist immediately. Closing or quitting the application must not lose saved data.

**FR-30 — Backup**

The application shall allow the user to export a backup containing all ledger data.

**FR-31 — Restore**

The application shall allow the user to restore a previously exported backup, with a confirmation before replacing current data.

**FR-32 — CSV export**

The user shall be able to export transaction history to CSV for use in spreadsheet applications.

**FR-33 — Data reset**

The user shall be able to erase all local ledger data through a clearly labelled settings action with strong confirmation.

---

## 5. User interface requirements

### 5.1 Design principles

The interface shall be:

- Minimal and uncluttered.
- Native-feeling on macOS.
- Understandable without financial or accounting knowledge.
- Optimised for fast entry.
- Consistent in how it presents positive and negative money movements.
- Usable with a trackpad, mouse, and keyboard.

The application should avoid presenting too many fields at once. Optional details should remain optional.

### 5.2 Main navigation

A sidebar is recommended, with these destinations:

1. **Overview** — balance and recent activity.
2. **Transactions** — complete transaction history.
3. **People** — money lent and borrowed.
4. **Insights** — spending summaries and charts.
5. **Settings** — currency, categories, backup, and preferences.

### 5.3 Overview screen

The overview screen should contain:

- A large combined available balance.
- Current-month expense and income summaries.
- Outstanding money owed to the user.
- Outstanding money the user owes.
- Quick-add buttons.
- Recent transactions.

The balance should be the most visually prominent element.

### 5.4 Add transaction interface

The add-transaction interface should use a compact form or sheet.

For a normal expense, the amount field should receive focus immediately. The user should be able to enter an amount, optionally choose a category and description, and save.

Recommended order:

1. Amount.
2. Category.
3. Description.
4. Date (pre-filled with today).
5. Save.

The interface should not ask the user to select an account.

### 5.5 People screen

The People screen should have clear sections or filters for:

- People who owe me.
- People I owe.

Each person row should show their name and outstanding amount. A person detail view should make it easy to record a repayment.

### 5.6 Transaction history

Each transaction row should show:

- A short description or category.
- Date.
- Transaction type.
- Amount.

The sign and styling should make direction obvious. For example, expenses reduce the balance and income increases it. Colour must not be the only indicator; text or icons should also identify the type.

### 5.7 Empty states

The application shall provide helpful empty states, for example:

- No transactions yet: prompt the user to add their first expense or income.
- No outstanding loans: explain that lending and borrowing records will appear here.
- No data for selected period: explain that no transactions were found.

---

## 6. Data model

A relational database such as SQLite is recommended.

### 6.1 Transaction

A transaction represents a money movement or a financial event.

Suggested fields:

| Field | Type | Description |
|---|---|---|
| id | UUID / text | Unique identifier |
| type | enum | expense, income, lend, borrow, lend_repayment, borrow_repayment, reimbursement, opening_adjustment |
| amount_minor | integer | Amount in the currency's smallest unit |
| date | date/time | Transaction date |
| category_id | nullable foreign key | Category, where applicable |
| person_id | nullable foreign key | Related person, where applicable |
| linked_record_id | nullable foreign key | Related lending/borrowing record |
| description | text | Optional note |
| created_at | date/time | Creation timestamp |
| updated_at | date/time | Last modification timestamp |
| status | enum | active or void |

**Money representation:** Store amounts as integer minor units (for example, paisa for PKR) rather than floating-point values, to avoid rounding errors. Display amounts in the selected currency's normal format.

### 6.2 Person

| Field | Type | Description |
|---|---|---|
| id | UUID / text | Unique identifier |
| name | text | Person's display name |
| note | nullable text | Optional note |
| created_at | date/time | Creation timestamp |

A person can have multiple lending and borrowing records.

### 6.3 Debt record

A debt record represents one instance of money lent or borrowed.

| Field | Type | Description |
|---|---|---|
| id | UUID / text | Unique identifier |
| person_id | foreign key | Related person |
| direction | enum | lent_by_user or borrowed_by_user |
| original_amount_minor | integer | Initial amount |
| date_created | date/time | Date money was lent or borrowed |
| due_date | nullable date | Optional expected settlement date |
| note | nullable text | Optional details |
| status | enum | open, settled, void |

The outstanding amount should be derived from the original amount minus linked repayments. It should not be independently edited.

### 6.4 Category

| Field | Type | Description |
|---|---|---|
| id | UUID / text | Unique identifier |
| name | text | Category name |
| applies_to | enum | expense, income, or both |
| is_active | boolean | Whether it is available for new transactions |
| icon | nullable text | Optional icon identifier |

### 6.5 Settings

Settings should include:

- Selected currency.
- Opening balance and effective date.
- Preferred date format.
- Optional week-start preference.
- Theme preference (system, light, dark).

### 6.6 Data integrity

- Each record must have a unique identifier.
- Repayments must reference a valid debt record.
- A repayment's direction must match the linked debt record.
- A settled debt record must have no outstanding amount.
- Voided transactions must not affect balances or summaries.
- Deactivated categories must remain associated with historical transactions.
- Deleting a person must not silently delete financial history. Prefer preventing deletion while records exist or offering an archive option.

---

## 7. Core calculations and examples

### 7.1 Example ledger

Assume the user starts with Rs. 10,000.

| Event | Balance impact | Available balance |
|---|---:|---:|
| Opening balance | +10,000 | 10,000 |
| Lunch | -450 | 9,550 |
| University fare | -200 | 9,350 |
| Lend friend money | -1,000 | 8,350 |
| Friend repays | +500 | 8,850 |
| Receive allowance | +5,000 | 13,850 |
| Borrow from another friend | +2,000 | 15,850 |
| Repay borrowed money | -500 | 15,350 |

At the end:

- Available balance: Rs. 15,350.
- Money owed to the user: Rs. 500.
- Money the user owes: Rs. 1,500.
- Ordinary expenses: Rs. 650.
- Ordinary income: Rs. 5,000.

The dashboard must not incorrectly report the Rs. 1,000 lent as an expense or the Rs. 2,000 borrowed as income.

### 7.2 Derived figures

**Total outstanding lent**

Sum of original active lending records minus their linked repayments.

**Total outstanding borrowed**

Sum of original active borrowing records minus their linked repayments.

**Total ordinary expenses**

Sum of active expense transactions for the selected date range. Reimbursements may be displayed separately and optionally subtracted to show net spending.

**Total ordinary income**

Sum of active income transactions for the selected date range. Repayments received are excluded.

**Available balance**

Opening balance plus all active balance-affecting transaction impacts.

### 7.3 Historical balance

The application should be able to calculate the balance as of a selected date by applying transactions on or before that date. This supports a future balance-over-time chart and historical review.

---

## 8. Non-functional requirements

### 8.1 Performance

- The dashboard should appear promptly after launch for a typical personal ledger.
- Saving a transaction should feel immediate.
- Searching and filtering a few thousand transactions should remain responsive.
- Charts should not block normal transaction entry.

### 8.2 Reliability

- Saved transactions must survive normal application restarts.
- Database writes should be atomic.
- The application should handle unexpected termination without corrupting the ledger.
- Backup creation and restore must provide clear success or failure feedback.

### 8.3 Privacy and security

- Financial data should remain local by default.
- The application must not transmit financial records to a remote server.
- No analytics or telemetry should include transaction descriptions, amounts, or people's names.
- The database and backup files should be stored in appropriate user application-data locations.
- The application should rely on macOS user-level file protections. Optional encrypted backups may be considered for a later release.

### 8.4 Usability and accessibility

- Use standard macOS controls and navigation conventions.
- Support keyboard navigation and visible focus.
- Provide readable text and sufficient contrast.
- Do not rely on colour alone to distinguish transaction types.
- Use plain-language labels such as “Money lent” rather than accounting terminology.
- Support common macOS display scaling and window resizing.

### 8.5 Maintainability

The codebase should separate:

- User interface.
- Transaction and balance calculation logic.
- Data persistence.
- Validation.
- Reporting and analytics.

Balance calculations should be implemented in a testable domain/service layer rather than duplicated in UI components.

---

## 9. Error handling and edge cases

The application must handle the following cases:

1. User enters an empty, zero, negative, or invalid amount.
2. User attempts to repay more than the outstanding amount.
3. User edits the original amount of a loan after repayments have been recorded.
4. User deletes or voids a transaction that has linked repayments.
5. User changes the date of a transaction, affecting historical summaries.
6. User records a transaction that makes the available balance negative.
7. User enters two records for the same person.
8. User has a person who both owes them money and is owed money by them.
9. User restores a backup that contains records already present in the current database.
10. User selects a date range with no transactions.
11. User deactivates a category that is used by older transactions.
12. User changes currency settings after recording transactions.

For case 12, changing the currency must not silently convert existing amounts. The first release should either prevent changing currency after transactions exist or require an explicit confirmation that the change affects display only. The safer initial behaviour is to lock the currency after the first financial transaction and explain how to start a new ledger if a different currency is needed.

For editing a loan after repayments, the system must recalculate the outstanding amount and reject a new original amount that is lower than repayments already recorded, unless the user first adjusts or voids those repayments.

---

## 10. Suggested technical architecture

The implementation technology is not mandated by this SRS. A native macOS stack is recommended.

### 10.1 Recommended stack

| Layer | Suggested technology | Responsibility |
|---|---|---|
| UI | SwiftUI | Native macOS interface |
| Application logic | Swift | Transaction rules, validation, calculations |
| Persistence | SQLite (via SwiftData or a SQLite library) | Local structured storage |
| Charts | Swift Charts | Spending summaries and trends |
| Export | Swift / Foundation | CSV and backup generation |
| Testing | XCTest | Unit and UI tests |

SwiftUI with a local SQLite-backed persistence layer is a sensible choice for a Mac-first application. If future iOS support becomes important, much of the domain logic and data model can be shared.

### 10.2 Architectural modules

**Presentation layer**
- Overview view.
- Transaction list and forms.
- People and debt views.
- Insights.
- Settings.

**Domain layer**
- Transaction model.
- Debt and repayment rules.
- Balance calculator.
- Category and reporting logic.
- Validation.

**Data layer**
- Database access.
- Repositories.
- Backup and restore.
- CSV export.

The balance calculator should be a single source of truth. Every screen must obtain balances from the same calculation service.

---

## 11. Development plan and acceptance gates

Development should proceed in small stages. Each stage should produce a usable, testable result before the next begins.

### Stage 1 — Application shell and local data

**Goal:** Establish the native macOS application structure and reliable local persistence.

Tasks:
- Create the application and main navigation.
- Implement database schema and migrations.
- Implement currency and opening-balance setup.
- Add settings storage.

**Exit criteria:**
- Application launches and displays the setup flow.
- Opening balance and currency persist after restart.
- Database can be created on a clean installation.

### Stage 2 — Basic income and expense tracking

**Goal:** Make the core application useful for everyday spending.

Tasks:
- Implement add expense and add income.
- Implement transaction list.
- Implement edit and void/delete flows.
- Implement combined balance calculation.
- Add default categories.

**Exit criteria:**
- User can record, edit, and remove/void income and expenses.
- Balance updates correctly after every operation.
- Transactions remain after application restart.
- Invalid amounts are rejected.

### Stage 3 — Lending, borrowing, and repayments

**Goal:** Correctly represent money that is expected to be returned.

Tasks:
- Implement people records.
- Implement lending and borrowing records.
- Implement partial and full repayments.
- Implement outstanding totals and settled status.
- Implement person detail views.

**Exit criteria:**
- Lending reduces available balance but does not increase expense totals.
- Borrowing increases available balance but does not increase income totals.
- Repayments update balances and outstanding amounts correctly.
- Over-repayment is prevented by default.
- Fully settled records remain visible in history.

### Stage 4 — Insights and transaction discovery

**Goal:** Help the user understand spending patterns.

Tasks:
- Implement date-range selection.
- Implement category breakdown.
- Implement monthly income and expense summaries.
- Implement transaction search and filters.
- Implement historical balance calculation.

**Exit criteria:**
- User can view monthly spending totals.
- Category totals match the underlying transactions.
- Lending, borrowing, and repayments are excluded from ordinary income/expense figures.
- Search and filters return correct results.

### Stage 5 — Backup, export, polish, and release

**Goal:** Make the application dependable for long-term personal use.

Tasks:
- Implement full backup and restore.
- Implement CSV export.
- Add empty states and error messages.
- Add keyboard shortcuts and accessibility improvements.
- Test database recovery and edge cases.
- Package and sign the macOS application as appropriate for distribution.

**Exit criteria:**
- User can export and restore a complete backup.
- CSV export contains expected transaction fields.
- Core flows work with a realistic transaction history.
- No known data-loss issue remains in tested flows.

---

## 12. Testing requirements

### 12.1 Unit tests

At minimum, unit tests must cover:

- Balance calculation for each transaction type.
- Partial repayment.
- Full repayment.
- Multiple loans for one person.
- Person who both owes and is owed money.
- Voided transactions.
- Editing a transaction.
- Date-range totals.
- Category totals.
- Negative balance.
- Opening-balance adjustment.

### 12.2 Integration tests

Test that:

- Transactions are correctly saved and retrieved.
- Repayment links remain valid.
- Database migrations preserve existing data.
- Backup and restore preserve ledger contents.
- CSV export reflects stored records.

### 12.3 Acceptance test examples

**Test 1 — Expense**

Given an opening balance of Rs. 10,000, when the user records an expense of Rs. 450, the available balance must become Rs. 9,550 and monthly expenses must increase by Rs. 450.

**Test 2 — Lending**

Given an available balance of Rs. 10,000, when the user lends Rs. 1,000, the available balance must become Rs. 9,000, the outstanding lent amount must become Rs. 1,000, and ordinary expenses must remain unchanged.

**Test 3 — Partial repayment received**

Given an outstanding lending record of Rs. 1,000, when the person repays Rs. 400, the available balance must increase by Rs. 400 and the outstanding lent amount must become Rs. 600.

**Test 4 — Borrowing**

Given an available balance of Rs. 5,000, when the user borrows Rs. 2,000, the available balance must become Rs. 7,000, the outstanding borrowed amount must become Rs. 2,000, and ordinary income must remain unchanged.

**Test 5 — Repayment made**

Given an outstanding borrowing record of Rs. 2,000, when the user repays Rs. 500, the available balance must decrease by Rs. 500 and the outstanding borrowed amount must become Rs. 1,500.

**Test 6 — No separate accounts**

The application must not require the user to choose cash, bank, or wallet when recording an expense or income.

---

## 13. Future enhancements (not required for version 1)

The following may be considered after the core application is stable:

- iPhone companion application.
- Optional iCloud sync between the user's own devices.
- macOS menu-bar quick entry.
- Keyboard-first transaction entry.
- Recurring expenses and income.
- Optional reminders for due repayments.
- Receipt attachments.
- Encrypted backups.
- Import from CSV.
- Widgets showing current balance.
- Tags in addition to categories.
- Optional spending budgets, only if users find them useful.

These features must not complicate the initial release or make the core transaction-entry flow slower.

---

## 14. Final product definition

The first release is complete when a user can:

1. Open the application and enter their starting balance.
2. Quickly record everyday income and expenses.
3. Record money lent to and borrowed from other people.
4. Record partial or full repayments.
5. See one accurate combined available-money balance.
6. See how much others owe them and how much they owe others.
7. Review where their money went over a chosen period.
8. Search and correct their transaction history.
9. Back up their data and export transactions.

The application succeeds if it makes everyday money tracking easy enough that the user actually keeps using it. It should be a personal ledger with a friendly interface—not a miniature accounting department.
