import Foundation

/// An in-memory snapshot of everything the user has recorded.
///
/// This is the single source of truth for every figure the app shows. Screens never
/// add amounts up themselves; they ask the ledger.
public struct Ledger {
    public private(set) var settings: LedgerSettings
    /// Every entry, including cancelled (void) ones.
    public private(set) var entries: [Entry]
    public private(set) var people: [Person]
    public private(set) var categories: [LedgerCategory]

    private var entryIndex: [UUID: Int] = [:]
    private var personIndex: [UUID: Person] = [:]
    private var categoryIndex: [UUID: LedgerCategory] = [:]
    private var repaymentsByDebt: [UUID: [Entry]] = [:]
    private var reimbursementsByExpense: [UUID: [Entry]] = [:]

    public init(settings: LedgerSettings, entries: [Entry] = [], people: [Person] = [], categories: [LedgerCategory] = []) {
        self.settings = settings
        self.entries = entries
        self.people = people
        self.categories = categories
        rebuildIndexes()
    }

    private mutating func rebuildIndexes() {
        entries.sort(by: Ledger.newestFirst)
        entryIndex = Dictionary(uniqueKeysWithValues: entries.enumerated().map { ($1.id, $0) })
        personIndex = Dictionary(uniqueKeysWithValues: people.map { ($0.id, $0) })
        categoryIndex = Dictionary(uniqueKeysWithValues: categories.map { ($0.id, $0) })
        repaymentsByDebt = Dictionary(grouping: entries.filter { $0.debtID != nil }, by: { $0.debtID! })
        reimbursementsByExpense = Dictionary(grouping: entries.filter { $0.reimbursesID != nil }, by: { $0.reimbursesID! })
    }

    /// Newest day first; within a day, most recently created first.
    public static func newestFirst(_ a: Entry, _ b: Entry) -> Bool {
        if a.date != b.date { return a.date > b.date }
        return a.createdAt > b.createdAt
    }

    public var calendar: Calendar { settings.calendar }
    public var currency: Currency { settings.currency }

    /// True once anything financial has been recorded. The currency locks at that point.
    public var hasEntries: Bool { !entries.isEmpty }

    // MARK: Lookup

    public func entry(_ id: UUID?) -> Entry? {
        guard let id = id, let index = entryIndex[id] else { return nil }
        return entries[index]
    }

    public func person(_ id: UUID?) -> Person? {
        guard let id = id else { return nil }
        return personIndex[id]
    }

    public func category(_ id: UUID?) -> LedgerCategory? {
        guard let id = id else { return nil }
        return categoryIndex[id]
    }

    /// Finds a person by name, ignoring case and surrounding spaces.
    public func person(named name: String) -> Person? {
        let key = Ledger.nameKey(name)
        guard !key.isEmpty else { return nil }
        return people.first { Ledger.nameKey($0.name) == key }
    }

    static func nameKey(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    public func categories(for kind: CategoryKind, includeInactive: Bool = false) -> [LedgerCategory] {
        categories
            .filter { $0.kind == kind && (includeInactive || $0.isActive) }
            .sorted { $0.sortOrder == $1.sortOrder ? $0.name < $1.name : $0.sortOrder < $1.sortOrder }
    }

    public func repayments(of debtID: UUID, includeVoid: Bool = false) -> [Entry] {
        (repaymentsByDebt[debtID] ?? []).filter { includeVoid || !$0.isVoid }.sorted { $0.date == $1.date ? $0.createdAt < $1.createdAt : $0.date < $1.date }
    }

    public func reimbursements(of expenseID: UUID) -> [Entry] {
        (reimbursementsByExpense[expenseID] ?? []).filter { !$0.isVoid }
    }

    public var activeEntries: [Entry] { entries.filter { !$0.isVoid } }

    // MARK: Balance

    /// Money available after everything recorded on or before `day` (all time if nil).
    public func balance(asOf day: LocalDate? = nil) -> Int64 {
        var total = settings.openingBalance
        for entry in entries where !entry.isVoid {
            if let day = day, entry.date > day { continue }
            total += entry.balanceImpact
        }
        return total
    }

    /// The closing balance of each day in `range`, oldest first.
    public func dailyBalances(in range: DayRange) -> [(day: LocalDate, balance: Int64)] {
        var running = balance(asOf: range.start.adding(days: -1, calendar: calendar))
        let byDay = Dictionary(grouping: activeEntries.filter { range.contains($0.date) }, by: \.date)
        var result: [(LocalDate, Int64)] = []
        var day = range.start
        while day <= range.end {
            running += (byDay[day] ?? []).reduce(0) { $0 + $1.balanceImpact }
            result.append((day, running))
            day = day.adding(days: 1, calendar: calendar)
        }
        return result
    }

    // MARK: Period totals

    public func totals(in range: DayRange) -> PeriodTotals {
        var totals = PeriodTotals()
        for entry in entries where !entry.isVoid && range.contains(entry.date) {
            switch entry.kind {
            case .expense: totals.spent += entry.amount
            case .income: totals.received += entry.amount
            case .reimbursement: totals.reimbursed += entry.amount
            case .lend: totals.lent += entry.amount
            case .borrow: totals.borrowed += entry.amount
            case .repaymentReceived: totals.repaidToYou += entry.amount
            case .repaymentMade: totals.repaidByYou += entry.amount
            case .adjustment: totals.adjustments += entry.amount
            }
        }
        return totals
    }

    /// Spending (or income) per category in `range`, largest first.
    public func categoryBreakdown(_ kind: CategoryKind, in range: DayRange) -> [CategoryTotal] {
        let entryKind: EntryKind = kind == .expense ? .expense : .income
        var sums: [UUID?: (Int64, Int)] = [:]
        for entry in entries where !entry.isVoid && entry.kind == entryKind && range.contains(entry.date) {
            let current = sums[entry.categoryID] ?? (0, 0)
            sums[entry.categoryID] = (current.0 + entry.amount, current.1 + 1)
        }
        let grand = sums.values.reduce(0) { $0 + $1.0 }
        return sums.map { id, value in
            CategoryTotal(category: category(id), amount: value.0, count: value.1,
                          share: grand == 0 ? 0 : Double(value.0) / Double(grand))
        }
        .sorted { $0.amount == $1.amount ? $0.name < $1.name : $0.amount > $1.amount }
    }

    /// Spent vs received split into buckets that suit the length of `range`.
    public func trend(in range: DayRange) -> [TrendBucket] {
        let granularity = TrendBucket.Granularity.suited(to: range, calendar: calendar)
        var buckets: [TrendBucket] = []
        var cursor = range.start
        while cursor <= range.end {
            let next: LocalDate
            switch granularity {
            case .day: next = cursor.adding(days: 1, calendar: calendar)
            case .week: next = Ledger.startOfWeek(containing: cursor, calendar: calendar).adding(days: 7, calendar: calendar)
            case .month: next = cursor.startOfMonth.adding(months: 1, calendar: calendar)
            }
            let bucketEnd = min(next.adding(days: -1, calendar: calendar), range.end)
            let totals = totals(in: DayRange(start: cursor, end: bucketEnd))
            buckets.append(TrendBucket(range: DayRange(start: cursor, end: bucketEnd), granularity: granularity,
                                       spent: totals.spent, received: totals.received))
            cursor = next
        }
        return buckets
    }

    static func startOfWeek(containing day: LocalDate, calendar: Calendar) -> LocalDate {
        let date = day.date(in: calendar)
        let weekday = calendar.component(.weekday, from: date)
        let offset = (weekday - calendar.firstWeekday + 7) % 7
        return day.adding(days: -offset, calendar: calendar)
    }

    // MARK: Lending and borrowing

    public func debtSummary(_ debtID: UUID, today: LocalDate = .today()) -> DebtSummary? {
        guard let opening = entry(debtID), opening.kind.opensDebt, let direction = opening.kind.debtDirection else { return nil }
        let repayments = self.repayments(of: debtID)
        let repaid = repayments.reduce(0) { $0 + $1.amount }
        return DebtSummary(
            opening: opening,
            person: person(opening.personID),
            direction: direction,
            repayments: repayments,
            repaid: repaid,
            today: today,
            calendar: calendar
        )
    }

    /// Every lending and borrowing record, newest first.
    public func debts(includeVoid: Bool = false, today: LocalDate = .today()) -> [DebtSummary] {
        entries
            .filter { $0.kind.opensDebt && (includeVoid || !$0.isVoid) }
            .compactMap { debtSummary($0.id, today: today) }
    }

    public func openDebts(today: LocalDate = .today()) -> [DebtSummary] {
        debts(today: today).filter { $0.state == .open }
    }

    /// Total still owed to the user across everyone.
    public var owedToYou: Int64 {
        debts().filter { $0.direction == .lent }.reduce(0) { $0 + $1.outstanding }
    }

    /// Total the user still owes across everyone.
    public var youOwe: Int64 {
        debts().filter { $0.direction == .borrowed }.reduce(0) { $0 + $1.outstanding }
    }

    public func personSummary(_ personID: UUID, today: LocalDate = .today()) -> PersonSummary? {
        guard let person = person(personID) else { return nil }
        let records = debts(includeVoid: true, today: today).filter { $0.opening.personID == personID }
        let lastActivity = entries.filter { $0.personID == personID && !$0.isVoid }.map(\.date).max()
        return PersonSummary(person: person, records: records, lastActivity: lastActivity)
    }

    /// Everyone with at least one record, most money outstanding first.
    public func personSummaries(today: LocalDate = .today()) -> [PersonSummary] {
        people
            .compactMap { personSummary($0.id, today: today) }
            .filter { !$0.records.isEmpty || !$0.person.isArchived }
            .sorted {
                let a = $0.owesYou + $0.youOwe, b = $1.owesYou + $1.youOwe
                return a == b ? $0.person.name.localizedCaseInsensitiveCompare($1.person.name) == .orderedAscending : a > b
            }
    }

    /// Open records that are overdue or due within `days`, most urgent first.
    public func dueSoon(within days: Int = 7, today: LocalDate = .today()) -> [DebtSummary] {
        openDebts(today: today)
            .filter { ($0.daysUntilDue ?? Int.max) <= days }
            .sorted { ($0.daysUntilDue ?? 0) < ($1.daysUntilDue ?? 0) }
    }

    // MARK: Search

    public func entries(matching query: EntryQuery) -> [Entry] {
        let needle = query.text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return entries.filter { entry in
            if entry.isVoid && !query.includeVoid { return false }
            if let range = query.range, !range.contains(entry.date) { return false }
            if !query.kinds.isEmpty && !query.kinds.contains(entry.kind) { return false }
            if let categoryID = query.categoryID, entry.categoryID != categoryID { return false }
            if let personID = query.personID, entry.personID != personID { return false }
            if needle.isEmpty { return true }
            return searchableText(for: entry).contains(needle)
        }
    }

    private func searchableText(for entry: Entry) -> String {
        [entry.note, person(entry.personID)?.name ?? "", category(entry.categoryID)?.name ?? "", entry.kind.label]
            .joined(separator: " ")
            .lowercased()
    }

    // MARK: Display

    /// A short human title for a list row.
    public func title(for entry: Entry) -> String {
        let name = person(entry.personID)?.name ?? "someone"
        switch entry.kind {
        case .lend: return "Lent to \(name)"
        case .borrow: return "Borrowed from \(name)"
        case .repaymentReceived: return "\(name) paid you back"
        case .repaymentMade: return "You paid \(name) back"
        case .adjustment: return "Balance correction"
        case .reimbursement:
            if !entry.trimmedNote.isEmpty { return entry.trimmedNote }
            if let expense = self.entry(entry.reimbursesID) { return "Paid back for \(title(for: expense))" }
            return "Money paid back to you"
        case .expense, .income:
            if !entry.trimmedNote.isEmpty { return entry.trimmedNote }
            return category(entry.categoryID)?.name ?? entry.kind.label
        }
    }

    // MARK: Applying changes

    /// The ledger after `changes` — what the store will hold once it saves them.
    public func applying(_ changes: ChangeSet) -> Ledger {
        var copy = self
        var byID = Dictionary(uniqueKeysWithValues: copy.entries.map { ($0.id, $0) })
        for id in changes.deletedEntryIDs { byID[id] = nil }
        for entry in changes.entries { byID[entry.id] = entry }
        copy.entries = Array(byID.values)

        var peopleByID = Dictionary(uniqueKeysWithValues: copy.people.map { ($0.id, $0) })
        for id in changes.deletedPersonIDs { peopleByID[id] = nil }
        for person in changes.people { peopleByID[person.id] = person }
        copy.people = Array(peopleByID.values)

        var categoriesByID = Dictionary(uniqueKeysWithValues: copy.categories.map { ($0.id, $0) })
        for id in changes.deletedCategoryIDs { categoriesByID[id] = nil }
        for category in changes.categories { categoriesByID[category.id] = category }
        copy.categories = Array(categoriesByID.values)

        if let settings = changes.settings { copy.settings = settings }
        copy.rebuildIndexes()
        return copy
    }
}

// MARK: - Result types

public struct PeriodTotals: Equatable {
    public var spent: Int64 = 0
    public var received: Int64 = 0
    public var reimbursed: Int64 = 0
    public var lent: Int64 = 0
    public var borrowed: Int64 = 0
    public var repaidToYou: Int64 = 0
    public var repaidByYou: Int64 = 0
    public var adjustments: Int64 = 0

    public init() {}

    /// Spending after money paid back for it.
    public var netSpent: Int64 { spent - reimbursed }
    /// What was left over from ordinary income after ordinary spending.
    public var kept: Int64 { received + reimbursed - spent }
}

public struct CategoryTotal: Identifiable, Equatable {
    /// Nil for entries the user left uncategorised.
    public let category: LedgerCategory?
    public let amount: Int64
    public let count: Int
    /// Fraction of the period total, 0…1.
    public let share: Double

    public var id: String { category?.id.uuidString ?? "uncategorised" }
    public var name: String { category?.name ?? "No category" }
}

public struct TrendBucket: Identifiable, Equatable {
    public enum Granularity: Equatable {
        case day, week, month

        static func suited(to range: DayRange, calendar: Calendar) -> Granularity {
            switch range.dayCount(calendar: calendar) {
            case ...31: return .day
            case ...120: return .week
            default: return .month
            }
        }
    }

    public let range: DayRange
    public let granularity: Granularity
    public let spent: Int64
    public let received: Int64

    public var id: LocalDate { range.start }
}

public struct DebtSummary: Identifiable, Equatable {
    public enum State: Equatable {
        case open, settled, cancelled
    }

    public let opening: Entry
    public let person: Person?
    public let direction: DebtDirection
    /// Active repayments, oldest first.
    public let repayments: [Entry]
    public let repaid: Int64
    /// Days until the due date (negative when overdue); nil without a due date or once closed.
    public let daysUntilDue: Int?

    init(opening: Entry, person: Person?, direction: DebtDirection, repayments: [Entry], repaid: Int64, today: LocalDate, calendar: Calendar) {
        self.opening = opening
        self.person = person
        self.direction = direction
        self.repayments = repayments
        self.repaid = repaid
        let isOpen = !opening.isVoid && repaid < opening.amount
        if isOpen, let due = opening.dueDate {
            daysUntilDue = today.days(until: due, calendar: calendar)
        } else {
            daysUntilDue = nil
        }
    }

    public var id: UUID { opening.id }
    public var original: Int64 { opening.amount }
    /// Zero for cancelled records so they never count toward totals.
    public var outstanding: Int64 { opening.isVoid ? 0 : max(0, original - repaid) }

    public var state: State {
        if opening.isVoid { return .cancelled }
        return outstanding == 0 ? .settled : .open
    }

    public var isOverdue: Bool { (daysUntilDue ?? 0) < 0 }

    /// 0…1, how much has been repaid.
    public var progress: Double { original == 0 ? 0 : min(1, Double(repaid) / Double(original)) }
}

public struct PersonSummary: Identifiable, Equatable {
    public let person: Person
    /// Every lending/borrowing record with this person, including cancelled ones.
    public let records: [DebtSummary]
    public let lastActivity: LocalDate?

    public var id: UUID { person.id }

    public var owesYou: Int64 {
        records.filter { $0.direction == .lent }.reduce(0) { $0 + $1.outstanding }
    }

    public var youOwe: Int64 {
        records.filter { $0.direction == .borrowed }.reduce(0) { $0 + $1.outstanding }
    }

    public var openRecords: [DebtSummary] { records.filter { $0.state == .open } }
    public var settledRecords: [DebtSummary] { records.filter { $0.state == .settled } }
    public var cancelledRecords: [DebtSummary] { records.filter { $0.state == .cancelled } }

    public var isSettledUp: Bool { owesYou == 0 && youOwe == 0 }
    public var hasOverdue: Bool { openRecords.contains(where: \.isOverdue) }
}

public struct EntryQuery: Equatable {
    public var text: String
    public var kinds: Set<EntryKind>
    public var categoryID: UUID?
    public var personID: UUID?
    public var range: DayRange?
    public var includeVoid: Bool

    public init(text: String = "", kinds: Set<EntryKind> = [], categoryID: UUID? = nil, personID: UUID? = nil,
                range: DayRange? = nil, includeVoid: Bool = false) {
        self.text = text
        self.kinds = kinds
        self.categoryID = categoryID
        self.personID = personID
        self.range = range
        self.includeVoid = includeVoid
    }
}
