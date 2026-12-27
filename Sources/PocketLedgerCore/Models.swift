import Foundation

// MARK: - Entry kinds

/// Every kind of money movement the ledger understands.
///
/// The raw values are what the database and backups store, so they must never change.
public enum EntryKind: String, Codable, CaseIterable, Identifiable {
    case expense
    case income
    /// Money received to cover something the user already paid for.
    case reimbursement
    /// Money the user gave to someone and expects back.
    case lend
    /// Money the user received from someone and must return.
    case borrow
    /// Someone returning money the user lent them.
    case repaymentReceived = "lend_repayment"
    /// The user returning money they borrowed.
    case repaymentMade = "borrow_repayment"
    /// A correction to make the app match the money the user really has.
    /// Its amount is signed; every other kind stores a positive amount.
    case adjustment = "opening_adjustment"

    public var id: String { rawValue }

    /// +1 if the entry adds to available money, −1 if it takes away.
    /// Adjustments carry their own sign in the amount.
    public var balanceDirection: Int64 {
        switch self {
        case .income, .reimbursement, .borrow, .repaymentReceived, .adjustment: return 1
        case .expense, .lend, .repaymentMade: return -1
        }
    }

    /// Opens a lending or borrowing record that repayments attach to.
    public var opensDebt: Bool { self == .lend || self == .borrow }

    public var isRepayment: Bool { self == .repaymentReceived || self == .repaymentMade }

    public var involvesPerson: Bool { opensDebt || isRepayment }

    public var usesCategory: Bool { self == .expense || self == .income }

    /// The plain-language name shown in lists and filters.
    public var label: String {
        switch self {
        case .expense: return "Spent"
        case .income: return "Received"
        case .reimbursement: return "Paid back to you"
        case .lend: return "Lent"
        case .borrow: return "Borrowed"
        case .repaymentReceived: return "Repayment received"
        case .repaymentMade: return "Repayment made"
        case .adjustment: return "Balance correction"
        }
    }
}

public enum DebtDirection: String, Codable {
    /// The user lent money; someone owes the user.
    case lent
    /// The user borrowed money; the user owes someone.
    case borrowed

    public var openingKind: EntryKind { self == .lent ? .lend : .borrow }
    public var repaymentKind: EntryKind { self == .lent ? .repaymentReceived : .repaymentMade }
}

extension EntryKind {
    public var debtDirection: DebtDirection? {
        switch self {
        case .lend, .repaymentReceived: return .lent
        case .borrow, .repaymentMade: return .borrowed
        default: return nil
        }
    }
}

// MARK: - Entry

/// One recorded money movement.
///
/// A lending or borrowing entry *is* the debt record: repayments point at it
/// through `debtID`, and the outstanding amount is always derived from them.
public struct Entry: Identifiable, Hashable, Codable {
    public var id: UUID
    public var kind: EntryKind
    /// Minor units. Positive for every kind except `adjustment`, which is signed.
    public var amount: Int64
    public var date: LocalDate
    public var categoryID: UUID?
    public var personID: UUID?
    /// For repayments: the lend/borrow entry being repaid.
    public var debtID: UUID?
    /// For reimbursements: the expense being covered, if the user linked one.
    public var reimbursesID: UUID?
    /// For lend/borrow: when the user expects it settled.
    public var dueDate: LocalDate?
    public var note: String
    public var isVoid: Bool
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        kind: EntryKind,
        amount: Int64,
        date: LocalDate,
        categoryID: UUID? = nil,
        personID: UUID? = nil,
        debtID: UUID? = nil,
        reimbursesID: UUID? = nil,
        dueDate: LocalDate? = nil,
        note: String = "",
        isVoid: Bool = false,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.kind = kind
        self.amount = amount
        self.date = date
        self.categoryID = categoryID
        self.personID = personID
        self.debtID = debtID
        self.reimbursesID = reimbursesID
        self.dueDate = dueDate
        self.note = note
        self.isVoid = isVoid
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    /// The signed effect on available money.
    public var balanceImpact: Int64 {
        kind == .adjustment ? amount : kind.balanceDirection * amount
    }

    public var trimmedNote: String { note.trimmingCharacters(in: .whitespacesAndNewlines) }
}

// MARK: - People

public struct Person: Identifiable, Hashable, Codable {
    public var id: UUID
    public var name: String
    public var note: String
    /// Hidden from pickers but kept so history stays intact.
    public var isArchived: Bool
    public var createdAt: Date

    public init(id: UUID = UUID(), name: String, note: String = "", isArchived: Bool = false, createdAt: Date = Date()) {
        self.id = id
        self.name = name
        self.note = note
        self.isArchived = isArchived
        self.createdAt = createdAt
    }
}

// MARK: - Categories

public enum CategoryKind: String, Codable, CaseIterable {
    case expense
    case income
}

public struct LedgerCategory: Identifiable, Hashable, Codable {
    public var id: UUID
    public var name: String
    public var kind: CategoryKind
    /// Inactive categories can't be chosen for new entries but stay on old ones.
    public var isActive: Bool
    /// An SF Symbol name.
    public var icon: String
    public var sortOrder: Int

    public init(id: UUID = UUID(), name: String, kind: CategoryKind, isActive: Bool = true, icon: String, sortOrder: Int) {
        self.id = id
        self.name = name
        self.kind = kind
        self.isActive = isActive
        self.icon = icon
        self.sortOrder = sortOrder
    }

    /// The starting set from the specification. Users can rename or deactivate any of them.
    public static func defaults() -> [LedgerCategory] {
        let expense: [(String, String)] = [
            ("Food", "fork.knife"),
            ("Transport", "car"),
            ("Groceries", "cart"),
            ("Education", "book.closed"),
            ("Entertainment", "film"),
            ("Shopping", "bag"),
            ("Bills", "doc.text"),
            ("Health", "cross.case"),
            ("Other", "ellipsis.circle")
        ]
        let income: [(String, String)] = [
            ("Allowance", "calendar"),
            ("Salary / work", "briefcase"),
            ("Gift", "gift"),
            ("Refund", "arrow.uturn.backward"),
            ("Other", "ellipsis.circle")
        ]
        return expense.enumerated().map { LedgerCategory(name: $1.0, kind: .expense, icon: $1.1, sortOrder: $0) }
            + income.enumerated().map { LedgerCategory(name: $1.0, kind: .income, icon: $1.1, sortOrder: $0) }
    }

    /// Icons offered when creating or editing a category.
    public static let iconChoices = [
        "fork.knife", "cup.and.saucer", "cart", "bag", "car", "bus", "fuelpump", "airplane",
        "house", "bolt", "drop", "wifi", "phone", "doc.text", "book.closed", "graduationcap",
        "film", "gamecontroller", "music.note", "sportscourt", "cross.case", "pills", "heart",
        "pawprint", "tshirt", "scissors", "wrench.and.screwdriver", "gift", "briefcase",
        "calendar", "banknote", "creditcard", "arrow.uturn.backward", "star", "leaf", "ellipsis.circle"
    ]
}

// MARK: - Settings

public enum AppearancePreference: String, Codable, CaseIterable {
    case system, light, dark
}

public enum DateStylePreference: String, Codable, CaseIterable {
    /// Follow the Mac's region settings.
    case system
    /// 26 Dec 2026
    case dayMonthYear
    /// Dec 26, 2026
    case monthDayYear
    /// 2026-12-26
    case iso
}

public struct LedgerSettings: Hashable, Codable {
    public var currency: Currency
    /// The money the user had when they started. May be negative or zero.
    public var openingBalance: Int64
    public var startDate: LocalDate
    /// 1 = Sunday … 7 = Saturday, matching `Calendar.firstWeekday`.
    public var firstWeekday: Int
    public var appearance: AppearancePreference
    public var dateStyle: DateStylePreference

    public init(
        currency: Currency,
        openingBalance: Int64 = 0,
        startDate: LocalDate = .today(),
        firstWeekday: Int = Calendar.current.firstWeekday,
        appearance: AppearancePreference = .system,
        dateStyle: DateStylePreference = .system
    ) {
        self.currency = currency
        self.openingBalance = openingBalance
        self.startDate = startDate
        self.firstWeekday = firstWeekday
        self.appearance = appearance
        self.dateStyle = dateStyle
    }

    /// A calendar honouring the user's week-start preference.
    public var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = .current
        calendar.timeZone = .current
        calendar.firstWeekday = firstWeekday
        return calendar
    }
}
