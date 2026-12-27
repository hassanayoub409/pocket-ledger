import Foundation

/// The reporting periods offered in Insights.
public enum Period: Hashable, Identifiable {
    case thisWeek
    case thisMonth
    case lastMonth
    case thisYear
    case custom(DayRange)

    public static let presets: [Period] = [.thisWeek, .thisMonth, .lastMonth, .thisYear]

    public var id: String {
        switch self {
        case .thisWeek: return "week"
        case .thisMonth: return "month"
        case .lastMonth: return "last-month"
        case .thisYear: return "year"
        case .custom: return "custom"
        }
    }

    public var label: String {
        switch self {
        case .thisWeek: return "This week"
        case .thisMonth: return "This month"
        case .lastMonth: return "Last month"
        case .thisYear: return "This year"
        case .custom: return "Custom"
        }
    }

    /// The days this period covers. Current periods end today rather than in the future.
    public func range(today: LocalDate = .today(), calendar: Calendar) -> DayRange {
        switch self {
        case .thisWeek:
            return DayRange(start: Ledger.startOfWeek(containing: today, calendar: calendar), end: today)
        case .thisMonth:
            return DayRange(start: today.startOfMonth, end: today)
        case .lastMonth:
            let start = today.startOfMonth.adding(months: -1, calendar: calendar)
            return DayRange(start: start, end: today.startOfMonth.adding(days: -1, calendar: calendar))
        case .thisYear:
            return DayRange(start: LocalDate(year: today.year, month: 1, day: 1), end: today)
        case .custom(let range):
            return range
        }
    }
}
