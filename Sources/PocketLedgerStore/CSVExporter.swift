import Foundation
import PocketLedgerCore

/// Exports the transaction history as CSV for spreadsheet apps.
public enum CSVExporter {
    public static let header = [
        "Date", "Type", "Description", "Category", "Person", "Amount", "Balance effect",
        "Currency", "Status", "Due date", "Linked to", "ID"
    ]

    /// Oldest first, so running totals in a spreadsheet read naturally.
    public static func csv(for ledger: Ledger, includeVoid: Bool = true) -> String {
        let rows = ledger.entries
            .filter { includeVoid || !$0.isVoid }
            .sorted { ($0.date, $0.createdAt) < ($1.date, $1.createdAt) }
            .map { row(for: $0, in: ledger) }
        // CRLF line endings, as RFC 4180 specifies and Excel expects.
        return ([header] + rows).map { $0.map(escape).joined(separator: ",") }.joined(separator: "\r\n") + "\r\n"
    }

    static func row(for entry: Entry, in ledger: Ledger) -> [String] {
        let linked = entry.debtID ?? entry.reimbursesID
        return [
            entry.date.isoString,
            entry.kind.label,
            ledger.title(for: entry),
            ledger.category(entry.categoryID)?.name ?? "",
            ledger.person(entry.personID)?.name ?? "",
            plain(entry.kind == .adjustment ? entry.amount.magnitude : UInt64(entry.amount), currency: ledger.currency),
            signed(entry.balanceImpact, currency: ledger.currency),
            ledger.currency.code,
            entry.isVoid ? "Crossed out" : "Active",
            entry.dueDate?.isoString ?? "",
            linked?.uuidString ?? "",
            entry.id.uuidString
        ]
    }

    /// Machine-friendly number: no symbol, no grouping, "." for decimals.
    static func plain(_ minor: UInt64, currency: Currency) -> String {
        let perMajor = UInt64(currency.minorUnitsPerMajor)
        guard currency.minorDigits > 0 else { return String(minor / perMajor) }
        let fraction = String(minor % perMajor)
        return "\(minor / perMajor)." + String(repeating: "0", count: currency.minorDigits - fraction.count) + fraction
    }

    static func signed(_ minor: Int64, currency: Currency) -> String {
        (minor < 0 ? "-" : "") + plain(minor.magnitude, currency: currency)
    }

    static func escape(_ field: String) -> String {
        var value = field
        // Stop spreadsheet apps from treating user text as a formula.
        if let first = value.first, "=+-@".contains(first), Double(value) == nil { value = "'" + value }
        if value.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" }) {
            return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return value
    }
}
