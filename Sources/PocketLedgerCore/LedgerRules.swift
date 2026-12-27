import Foundation

/// Everything one user action changes, saved atomically by the store.
///
/// Rules live here, in the domain layer: the ledger checks a requested change and
/// returns the exact records to write. The store only persists; it never decides.
public struct ChangeSet: Equatable {
    public var entries: [Entry] = []
    public var deletedEntryIDs: [UUID] = []
    public var people: [Person] = []
    public var deletedPersonIDs: [UUID] = []
    public var categories: [LedgerCategory] = []
    public var deletedCategoryIDs: [UUID] = []
    public var settings: LedgerSettings?

    public init(entries: [Entry] = [], deletedEntryIDs: [UUID] = [], people: [Person] = [], deletedPersonIDs: [UUID] = [],
                categories: [LedgerCategory] = [], deletedCategoryIDs: [UUID] = [], settings: LedgerSettings? = nil) {
        self.entries = entries
        self.deletedEntryIDs = deletedEntryIDs
        self.people = people
        self.deletedPersonIDs = deletedPersonIDs
        self.categories = categories
        self.deletedCategoryIDs = deletedCategoryIDs
        self.settings = settings
    }

    /// Both sets of changes; where the same record appears twice, `other` wins.
    public func merging(_ other: ChangeSet) -> ChangeSet {
        func merged<T: Identifiable>(_ a: [T], _ b: [T]) -> [T] where T.ID == UUID {
            let replaced = Set(b.map(\.id))
            return a.filter { !replaced.contains($0.id) } + b
        }
        return ChangeSet(
            entries: merged(entries, other.entries),
            deletedEntryIDs: deletedEntryIDs + other.deletedEntryIDs,
            people: merged(people, other.people),
            deletedPersonIDs: deletedPersonIDs + other.deletedPersonIDs,
            categories: merged(categories, other.categories),
            deletedCategoryIDs: deletedCategoryIDs + other.deletedCategoryIDs,
            settings: other.settings ?? settings
        )
    }

    public var isEmpty: Bool {
        entries.isEmpty && deletedEntryIDs.isEmpty && people.isEmpty && deletedPersonIDs.isEmpty
            && categories.isEmpty && deletedCategoryIDs.isEmpty && settings == nil
    }
}

/// A rule the user's change would break, phrased for a non-accountant.
public enum LedgerError: Error, Equatable {
    case amountNotPositive
    case amountTooLarge
    case correctionIsZero
    case personRequired
    case unknownPerson
    case unknownCategory
    case categoryDoesNotFit
    case categoryInactive
    case dueBeforeDate
    case unknownDebt
    case debtCancelled
    case wrongRepaymentDirection
    case repaymentBeforeDebt(LocalDate)
    case nothingOutstanding
    case repaymentExceedsOutstanding(outstanding: Int64)
    case amountBelowRepaid(repaid: Int64)
    case cannotChangeDebtWithRepayments
    case editingCancelledEntry
    case reimbursementTargetInvalid
    case unknownEntry
    case personHasHistory
    case emptyName
    case duplicateName
    case categoryInUse
    case currencyLocked
}

extension LedgerError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .amountNotPositive: return "The amount must be more than zero."
        case .amountTooLarge: return "That amount is too large."
        case .correctionIsZero: return "That's already your balance, so there's nothing to correct."
        case .personRequired: return "Add the person's name."
        case .unknownPerson: return "That person couldn't be found."
        case .unknownCategory: return "That category couldn't be found."
        case .categoryDoesNotFit: return "That category is for a different kind of entry."
        case .categoryInactive: return "That category is turned off. Pick another or turn it back on in Settings."
        case .dueBeforeDate: return "The pay-back date can't be before the day the money changed hands."
        case .unknownDebt: return "The original loan couldn't be found."
        case .debtCancelled: return "That loan has been crossed out. Bring it back first."
        case .wrongRepaymentDirection: return "This repayment doesn't match the loan's direction."
        case .repaymentBeforeDebt(let day): return "A repayment can't be dated before the loan itself (\(day.isoString))."
        case .nothingOutstanding: return "This has already been paid back in full."
        case .repaymentExceedsOutstanding: return "That's more than what's still owed."
        case .amountBelowRepaid: return "More than this has already been paid back. Change or cancel those repayments first."
        case .cannotChangeDebtWithRepayments: return "This loan already has repayments, so it can't be switched between lent and borrowed."
        case .editingCancelledEntry: return "This entry is crossed out. Bring it back before editing."
        case .reimbursementTargetInvalid: return "Money paid back can only be linked to something you spent."
        case .unknownEntry: return "That entry couldn't be found."
        case .personHasHistory: return "This person has records. Archive them instead, so your history stays complete."
        case .emptyName: return "Enter a name."
        case .duplicateName: return "That name is already in use."
        case .categoryInUse: return "This category is used by past entries. Turn it off instead, so your history stays intact."
        case .currencyLocked: return "The currency can't change once you've recorded money, because amounts would no longer be correct."
        }
    }
}

// MARK: - Editing rules

extension Ledger {
    /// Validates a new or edited entry and returns what to save.
    public func save(_ proposed: Entry, now: Date = Date()) throws -> ChangeSet {
        var entry = proposed
        let existing = self.entry(entry.id)
        var changes = ChangeSet()

        if existing?.isVoid == true { throw LedgerError.editingCancelledEntry }
        try checkAmount(of: entry)

        // Fields that don't apply to this kind are cleared rather than rejected.
        if !entry.kind.usesCategory { entry.categoryID = nil }
        if !entry.kind.involvesPerson { entry.personID = nil }
        if !entry.kind.isRepayment { entry.debtID = nil }
        if entry.kind != .reimbursement { entry.reimbursesID = nil }
        if !entry.kind.opensDebt { entry.dueDate = nil }
        entry.note = entry.trimmedNote

        if let categoryID = entry.categoryID {
            guard let category = category(categoryID) else { throw LedgerError.unknownCategory }
            let expected: CategoryKind = entry.kind == .expense ? .expense : .income
            if category.kind != expected { throw LedgerError.categoryDoesNotFit }
            if !category.isActive && existing?.categoryID != categoryID { throw LedgerError.categoryInactive }
        }

        if entry.kind.opensDebt {
            guard let personID = entry.personID else { throw LedgerError.personRequired }
            guard person(personID) != nil else { throw LedgerError.unknownPerson }
            if let due = entry.dueDate, due < entry.date { throw LedgerError.dueBeforeDate }
        }

        if entry.kind.isRepayment {
            guard let debt = self.entry(entry.debtID), debt.kind.opensDebt else { throw LedgerError.unknownDebt }
            if debt.isVoid { throw LedgerError.debtCancelled }
            if debt.kind.debtDirection?.repaymentKind != entry.kind { throw LedgerError.wrongRepaymentDirection }
            if entry.date < debt.date { throw LedgerError.repaymentBeforeDebt(debt.date) }
            entry.personID = debt.personID
            let others = repayments(of: debt.id).filter { $0.id != entry.id }.reduce(0) { $0 + $1.amount }
            let outstanding = debt.amount - others
            if outstanding <= 0 { throw LedgerError.nothingOutstanding }
            if entry.amount > outstanding { throw LedgerError.repaymentExceedsOutstanding(outstanding: outstanding) }
        }

        if entry.kind == .reimbursement, let target = entry.reimbursesID {
            guard let expense = self.entry(target), expense.kind == .expense else { throw LedgerError.reimbursementTargetInvalid }
        }

        if let old = existing {
            // A loan being edited keeps its repayments consistent.
            if old.kind.opensDebt {
                let allRepayments = repayments(of: old.id, includeVoid: true)
                if !allRepayments.isEmpty && entry.kind != old.kind { throw LedgerError.cannotChangeDebtWithRepayments }
                let repaid = repayments(of: old.id).reduce(0) { $0 + $1.amount }
                if entry.kind == old.kind && entry.amount < repaid { throw LedgerError.amountBelowRepaid(repaid: repaid) }
                if let earliest = allRepayments.map(\.date).min(), entry.date > earliest {
                    throw LedgerError.repaymentBeforeDebt(entry.date)
                }
                if entry.personID != old.personID {
                    for var repayment in allRepayments {
                        repayment.personID = entry.personID
                        repayment.updatedAt = now
                        changes.entries.append(repayment)
                    }
                }
            }
            // An expense that stops being an expense can't keep reimbursements pointing at it.
            if old.kind == .expense && entry.kind != .expense {
                for var reimbursement in reimbursements(of: old.id) {
                    reimbursement.reimbursesID = nil
                    reimbursement.updatedAt = now
                    changes.entries.append(reimbursement)
                }
            }
            entry.createdAt = old.createdAt
        } else {
            entry.createdAt = now
        }

        entry.isVoid = false
        entry.updatedAt = now
        changes.entries.append(entry)
        return changes
    }

    /// Records a repayment. When `splitExcess` is set, anything beyond what's owed is
    /// saved separately: as money received (for a loan you gave) or spent (for one you took).
    public func repay(debtID: UUID, amount: Int64, date: LocalDate, note: String = "",
                      splitExcess: Bool = false, now: Date = Date()) throws -> ChangeSet {
        guard let summary = debtSummary(debtID) else { throw LedgerError.unknownDebt }
        if summary.state == .cancelled { throw LedgerError.debtCancelled }
        if summary.outstanding == 0 { throw LedgerError.nothingOutstanding }
        if amount <= 0 { throw LedgerError.amountNotPositive }

        let repaymentAmount = splitExcess ? min(amount, summary.outstanding) : amount
        let repayment = Entry(kind: summary.direction.repaymentKind, amount: repaymentAmount, date: date,
                              personID: summary.opening.personID, debtID: debtID, note: note)
        var changes = try save(repayment, now: now)

        if splitExcess && amount > summary.outstanding {
            let name = summary.person?.name ?? "them"
            let extra = Entry(
                kind: summary.direction == .lent ? .income : .expense,
                amount: amount - summary.outstanding,
                date: date,
                note: summary.direction == .lent ? "Extra received from \(name)" : "Extra paid to \(name)",
                createdAt: now.addingTimeInterval(0.001)
            )
            changes.entries.append(contentsOf: try save(extra, now: now.addingTimeInterval(0.001)).entries)
        }
        return changes
    }

    /// Records a correction so the app's balance matches the money the user really has.
    public func correctBalance(to actual: Int64, on date: LocalDate, note: String = "", now: Date = Date()) throws -> ChangeSet {
        let difference = actual - balance()
        if difference == 0 { throw LedgerError.correctionIsZero }
        return try save(Entry(kind: .adjustment, amount: difference, date: date, note: note), now: now)
    }

    /// Cancels an entry. It stays in history but stops counting.
    /// Cancelling a loan also cancels its repayments.
    public func void(_ id: UUID, now: Date = Date()) throws -> ChangeSet {
        guard var entry = entry(id) else { throw LedgerError.unknownEntry }
        if entry.isVoid { return ChangeSet() }
        var changes = ChangeSet()
        if entry.kind.opensDebt {
            for var repayment in repayments(of: id) {
                repayment.isVoid = true
                repayment.updatedAt = now
                changes.entries.append(repayment)
            }
        }
        entry.isVoid = true
        entry.updatedAt = now
        changes.entries.append(entry)
        return changes
    }

    /// Brings a cancelled entry back.
    ///
    /// Restoring a loan restores its cancelled repayments, oldest first, as long as
    /// they still fit within the loan amount.
    public func restore(_ id: UUID, now: Date = Date()) throws -> ChangeSet {
        guard var entry = entry(id) else { throw LedgerError.unknownEntry }
        if !entry.isVoid { return ChangeSet() }
        var changes = ChangeSet()

        if entry.kind.isRepayment {
            guard let debt = self.entry(entry.debtID) else { throw LedgerError.unknownDebt }
            if debt.isVoid { throw LedgerError.debtCancelled }
            let outstanding = debt.amount - repayments(of: debt.id).reduce(0) { $0 + $1.amount }
            if entry.amount > outstanding { throw LedgerError.repaymentExceedsOutstanding(outstanding: outstanding) }
        }

        if entry.kind.opensDebt {
            var repaid: Int64 = 0
            for var repayment in repayments(of: id, includeVoid: true) {
                guard repaid + repayment.amount <= entry.amount else { continue }
                repaid += repayment.amount
                if repayment.isVoid {
                    repayment.isVoid = false
                    repayment.updatedAt = now
                    changes.entries.append(repayment)
                }
            }
        }

        entry.isVoid = false
        entry.updatedAt = now
        changes.entries.append(entry)
        return changes
    }

    /// Permanently removes an entry. Deleting a loan deletes its repayments too.
    public func delete(_ id: UUID, now: Date = Date()) throws -> ChangeSet {
        guard let entry = entry(id) else { throw LedgerError.unknownEntry }
        var changes = ChangeSet(deletedEntryIDs: [id])
        if entry.kind.opensDebt {
            changes.deletedEntryIDs += repayments(of: id, includeVoid: true).map(\.id)
        }
        if entry.kind == .expense {
            for var reimbursement in (entries.filter { $0.reimbursesID == id }) {
                reimbursement.reimbursesID = nil
                reimbursement.updatedAt = now
                changes.entries.append(reimbursement)
            }
        }
        return changes
    }

    // MARK: People

    /// Returns the existing person with this name, or a new one to be saved.
    public func resolvePerson(named name: String) throws -> (person: Person, changes: ChangeSet) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { throw LedgerError.personRequired }
        if var existing = person(named: trimmed) {
            var changes = ChangeSet()
            if existing.isArchived {
                existing.isArchived = false
                changes.people = [existing]
            }
            return (existing, changes)
        }
        let person = Person(name: trimmed)
        return (person, ChangeSet(people: [person]))
    }

    public func update(_ proposed: Person) throws -> ChangeSet {
        var person = proposed
        person.name = person.name.trimmingCharacters(in: .whitespacesAndNewlines)
        person.note = person.note.trimmingCharacters(in: .whitespacesAndNewlines)
        if person.name.isEmpty { throw LedgerError.emptyName }
        if let clash = self.person(named: person.name), clash.id != person.id { throw LedgerError.duplicateName }
        return ChangeSet(people: [person])
    }

    /// Deletes a person who has no history. People with records can only be archived.
    public func deletePerson(_ id: UUID) throws -> ChangeSet {
        guard person(id) != nil else { throw LedgerError.unknownPerson }
        if entries.contains(where: { $0.personID == id }) { throw LedgerError.personHasHistory }
        return ChangeSet(deletedPersonIDs: [id])
    }

    // MARK: Categories

    public func save(_ proposed: LedgerCategory) throws -> ChangeSet {
        var category = proposed
        category.name = category.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if category.name.isEmpty { throw LedgerError.emptyName }
        let clash = categories.contains {
            $0.id != category.id && $0.kind == category.kind && Ledger.nameKey($0.name) == Ledger.nameKey(category.name)
        }
        if clash { throw LedgerError.duplicateName }
        return ChangeSet(categories: [category])
    }

    /// Deletes a category nothing uses. Used categories can only be turned off.
    public func deleteCategory(_ id: UUID) throws -> ChangeSet {
        guard category(id) != nil else { throw LedgerError.unknownCategory }
        if entries.contains(where: { $0.categoryID == id }) { throw LedgerError.categoryInUse }
        return ChangeSet(deletedCategoryIDs: [id])
    }

    public func nextSortOrder(for kind: CategoryKind) -> Int {
        (categories.filter { $0.kind == kind }.map(\.sortOrder).max() ?? -1) + 1
    }

    // MARK: Settings

    public func update(_ proposed: LedgerSettings) throws -> ChangeSet {
        if proposed.currency != settings.currency && hasEntries { throw LedgerError.currencyLocked }
        return ChangeSet(settings: proposed)
    }

    // MARK: Helpers

    private func checkAmount(of entry: Entry) throws {
        let limit = AmountParser.maximumMajor * currency.minorUnitsPerMajor
        if entry.kind == .adjustment {
            if entry.amount == 0 { throw LedgerError.correctionIsZero }
        } else if entry.amount <= 0 {
            throw LedgerError.amountNotPositive
        }
        if entry.amount.magnitude > limit.magnitude { throw LedgerError.amountTooLarge }
    }
}
