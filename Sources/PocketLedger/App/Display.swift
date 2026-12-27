import PocketLedgerCore
import SwiftUI

/// Formats money and dates the way the user asked for in Settings.
struct Display {
    let money: MoneyFormatter
    let dateStyle: DateStylePreference
    let calendar: Calendar
    let today: LocalDate

    init(settings: LedgerSettings, today: LocalDate) {
        money = MoneyFormatter(currency: settings.currency)
        dateStyle = settings.dateStyle
        calendar = settings.calendar
        self.today = today
    }

    func amount(_ minor: Int64, sign: MoneyFormatter.SignStyle = .automatic) -> String {
        money.string(minor, sign: sign)
    }

    /// The amount as it affects the balance: `+Rs 500`, `−Rs 450`.
    func impact(of entry: Entry) -> String {
        money.string(entry.balanceImpact, sign: .always)
    }

    func date(_ day: LocalDate, includeYear: Bool? = nil) -> String {
        let showYear = includeYear ?? (day.year != today.year)
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = .current
        switch dateStyle {
        case .system:
            formatter.setLocalizedDateFormatFromTemplate(showYear ? "dMMMy" : "dMMM")
        case .dayMonthYear:
            formatter.dateFormat = showYear ? "d MMM yyyy" : "d MMM"
        case .monthDayYear:
            formatter.dateFormat = showYear ? "MMM d, yyyy" : "MMM d"
        case .iso:
            formatter.dateFormat = "yyyy-MM-dd"
        }
        return formatter.string(from: day.date(in: calendar))
    }

    /// "Today", "Yesterday", or a weekday with the date.
    func dayHeading(_ day: LocalDate) -> String {
        if day == today { return "Today" }
        if day == today.adding(days: -1, calendar: calendar) { return "Yesterday" }
        let weekday = DateFormatter()
        weekday.calendar = calendar
        weekday.locale = .current
        weekday.setLocalizedDateFormatFromTemplate("EEEE")
        return "\(weekday.string(from: day.date(in: calendar))), \(date(day))"
    }

    func monthName(_ day: LocalDate, includeYear: Bool = false) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = .current
        formatter.setLocalizedDateFormatFromTemplate(includeYear ? "MMMMy" : "MMMM")
        return formatter.string(from: day.date(in: calendar))
    }

    /// "Due in 3 days", "Due today", "Overdue by 2 days".
    func dueDescription(daysUntilDue days: Int) -> String {
        switch days {
        case ..<(-1): return "Overdue by \(-days) days"
        case -1: return "Overdue by 1 day"
        case 0: return "Due today"
        case 1: return "Due tomorrow"
        default: return "Due in \(days) days"
        }
    }
}

extension Binding where Value == LocalDate {
    /// Bridges to the `Date` a `DatePicker` needs.
    var asDate: Binding<Date> {
        Binding<Date>(get: { wrappedValue.date() }, set: { wrappedValue = LocalDate($0) })
    }
}
