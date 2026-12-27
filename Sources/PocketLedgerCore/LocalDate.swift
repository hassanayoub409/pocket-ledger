import Foundation

/// A calendar day with no time or time zone attached.
///
/// Transactions happen on a *day*, not at an instant. Storing them as plain
/// year/month/day values means a lunch recorded on the 3rd stays on the 3rd
/// even if the Mac's time zone changes later.
public struct LocalDate: Hashable, Comparable, Codable, CustomStringConvertible {
    public let year: Int
    public let month: Int
    public let day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    /// The day `date` falls on in `calendar`.
    public init(_ date: Date, calendar: Calendar = .ledger) {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: parts.year ?? 1970, month: parts.month ?? 1, day: parts.day ?? 1)
    }

    public static func today(calendar: Calendar = .ledger) -> LocalDate {
        LocalDate(Date(), calendar: calendar)
    }

    /// Parses the ISO form `yyyy-MM-dd`.
    public init?(isoString: String) {
        let parts = isoString.split(separator: "-")
        guard parts.count == 3,
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]),
              (1...12).contains(month), (1...31).contains(day)
        else { return nil }
        self.init(year: year, month: month, day: day)
    }

    /// The ISO form `yyyy-MM-dd`. Sorts correctly as a string.
    public var isoString: String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }

    public var description: String { isoString }

    /// Midnight at the start of this day in `calendar`.
    public func date(in calendar: Calendar = .ledger) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day)) ?? Date(timeIntervalSince1970: 0)
    }

    public func adding(days: Int, calendar: Calendar = .ledger) -> LocalDate {
        LocalDate(calendar.date(byAdding: .day, value: days, to: date(in: calendar)) ?? date(in: calendar), calendar: calendar)
    }

    public func adding(months: Int, calendar: Calendar = .ledger) -> LocalDate {
        LocalDate(calendar.date(byAdding: .month, value: months, to: date(in: calendar)) ?? date(in: calendar), calendar: calendar)
    }

    /// Whole days from `self` to `other` (positive when `other` is later).
    public func days(until other: LocalDate, calendar: Calendar = .ledger) -> Int {
        calendar.dateComponents([.day], from: date(in: calendar), to: other.date(in: calendar)).day ?? 0
    }

    public var startOfMonth: LocalDate { LocalDate(year: year, month: month, day: 1) }

    public static func < (lhs: LocalDate, rhs: LocalDate) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }

    // Encoded as the ISO string so backups and the database stay human-readable.
    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        guard let value = LocalDate(isoString: raw) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid date \(raw)")
        }
        self = value
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(isoString)
    }
}

/// An inclusive range of days.
public struct DayRange: Hashable {
    public let start: LocalDate
    public let end: LocalDate

    public init(start: LocalDate, end: LocalDate) {
        self.start = min(start, end)
        self.end = max(start, end)
    }

    public func contains(_ day: LocalDate) -> Bool {
        day >= start && day <= end
    }

    public func dayCount(calendar: Calendar = .ledger) -> Int {
        start.days(until: end, calendar: calendar) + 1
    }
}

extension Calendar {
    /// Gregorian calendar in the Mac's time zone. Ledger days are always Gregorian
    /// so that "2026-12-26" means the same day regardless of the system calendar.
    public static var ledger: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        calendar.locale = .current
        return calendar
    }
}
