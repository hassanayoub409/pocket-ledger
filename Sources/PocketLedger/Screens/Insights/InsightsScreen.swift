import PocketLedgerCore
import SwiftUI

/// Where the money went over a chosen period. Lending, borrowing and repayments
/// never appear in these figures; they're not spending or income.
struct InsightsScreen: View {
    let ledger: Ledger
    let display: Display

    @State private var periodID = Period.thisMonth.id
    @State private var customStart = LocalDate.today().startOfMonth
    @State private var customEnd = LocalDate.today()
    @State private var showsTable = false

    private var period: Period {
        if periodID == "custom" { return .custom(DayRange(start: customStart, end: customEnd)) }
        return Period.presets.first { $0.id == periodID } ?? .thisMonth
    }

    private var range: DayRange { period.range(today: display.today, calendar: ledger.calendar) }

    var body: some View {
        let range = self.range
        let totals = ledger.totals(in: range)
        let spending = ledger.categoryBreakdown(.expense, in: range)
        let income = ledger.categoryBreakdown(.income, in: range)
        let trend = ledger.trend(in: range)
        let hasActivity = totals.spent > 0 || totals.received > 0 || totals.reimbursed > 0

        ScreenScroll {
            ScreenHeader(title: "Insights", subtitle: "\(display.date(range.start, includeYear: true)) – \(display.date(range.end, includeYear: true))") {
                periodPicker
            }
            if periodID == "custom" { customRange }

            HStack(spacing: 12) {
                StatTile(label: "Spent", value: display.amount(totals.spent), kind: .expense,
                         note: totals.reimbursed > 0 ? "\(display.amount(totals.netSpent)) after \(display.amount(totals.reimbursed)) paid back" : nil)
                StatTile(label: "Received", value: display.amount(totals.received), kind: .income, note: nil)
                StatTile(label: totals.kept >= 0 ? "Kept" : "Spent more than received",
                         value: display.amount(abs(totals.kept)), kind: nil,
                         note: totals.kept >= 0 ? "Received minus spent" : "Spending was higher than income")
            }

            if !hasActivity {
                Card {
                    EmptyState(symbol: "chart.bar.xaxis", title: "No spending or income in this period",
                               message: "No transactions were found for these dates. Lending, borrowing and repayments aren't counted here.")
                }
            } else {
                Card {
                    VStack(alignment: .leading, spacing: 16) {
                        CardTitle(title: "Where your money went", detail: spending.isEmpty ? nil : display.amount(totals.spent))
                        if spending.isEmpty {
                            Text("Nothing spent in this period.")
                                .font(Typography.body)
                                .foregroundColor(Palette.inkSecondary)
                        } else {
                            CategoryBars(totals: spending, display: display, tint: Palette.moneyOut)
                        }
                    }
                }

                Card {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            CardTitle(title: "Money in and out")
                            Spacer()
                            LegendKey(color: Palette.moneyIn, label: "Received")
                            LegendKey(color: Palette.moneyOut, label: "Spent")
                            Toggle("Table", isOn: $showsTable)
                                .toggleStyle(.checkbox)
                                .font(Typography.caption)
                                .padding(.leading, 8)
                        }
                        if showsTable {
                            TrendTable(buckets: trend, display: display)
                        } else {
                            InOutChart(buckets: trend, display: display)
                                .frame(height: 220)
                        }
                    }
                }

                if !income.isEmpty {
                    Card {
                        VStack(alignment: .leading, spacing: 16) {
                            CardTitle(title: "Where your money came from", detail: display.amount(totals.received))
                            CategoryBars(totals: income, display: display, tint: Palette.moneyIn)
                        }
                    }
                }
            }

            Card {
                VStack(alignment: .leading, spacing: 14) {
                    CardTitle(title: "Your balance over time", detail: "Includes everything, loans too")
                    BalanceLineChart(points: ledger.dailyBalances(in: range), display: display)
                        .frame(height: 200)
                }
            }
        }
    }

    private var periodPicker: some View {
        Picker("Period", selection: $periodID) {
            ForEach(Period.presets) { Text($0.label).tag($0.id) }
            Text("Custom").tag("custom")
        }
        .labelsHidden()
        .pickerStyle(.segmented)
        .frame(width: 420)
    }

    private var customRange: some View {
        HStack(spacing: 8) {
            Text("From").font(Typography.label).foregroundColor(Palette.inkSecondary)
            DatePicker("From", selection: $customStart.asDate, displayedComponents: .date)
                .labelsHidden().datePickerStyle(.field).frame(width: 118)
            Text("to").font(Typography.label).foregroundColor(Palette.inkSecondary)
            DatePicker("To", selection: $customEnd.asDate, displayedComponents: .date)
                .labelsHidden().datePickerStyle(.field).frame(width: 118)
        }
    }
}

private struct StatTile: View {
    let label: String
    let value: String
    let kind: EntryKind?
    let note: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                if let kind = kind {
                    KindBadge(kind: kind, size: 22)
                } else {
                    Image(systemName: "equal")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(Palette.inkSecondary)
                        .frame(width: 22, height: 22)
                        .background(Circle().fill(Palette.surfaceSunken))
                }
                Text(label)
                    .font(Typography.label)
                    .foregroundColor(Palette.inkSecondary)
            }
            Text(value)
                .font(Typography.figure)
                .foregroundColor(Palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(note ?? " ")
                .font(Typography.caption)
                .foregroundColor(Palette.inkTertiary)
                .lineLimit(1)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.surface))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Palette.hairline))
        .accessibilityElement(children: .combine)
    }
}

/// The same figures as the chart, as rows.
private struct TrendTable: View {
    let buckets: [TrendBucket]
    let display: Display

    var body: some View {
        VStack(spacing: 0) {
            row("Period", "Received", "Spent", isHeader: true)
            ForEach(buckets.filter { $0.spent > 0 || $0.received > 0 }) { bucket in
                Hairline()
                row(label(for: bucket), display.amount(bucket.received), display.amount(bucket.spent), isHeader: false)
            }
        }
    }

    private func row(_ a: String, _ b: String, _ c: String, isHeader: Bool) -> some View {
        HStack {
            Text(a).frame(maxWidth: .infinity, alignment: .leading)
            Text(b).frame(width: 130, alignment: .trailing)
            Text(c).frame(width: 130, alignment: .trailing)
        }
        .font(isHeader ? Typography.label : Typography.body)
        .monospacedDigit()
        .foregroundColor(isHeader ? Palette.inkSecondary : Palette.ink)
        .padding(.vertical, 7)
    }

    private func label(for bucket: TrendBucket) -> String {
        switch bucket.granularity {
        case .day: return display.dayHeading(bucket.range.start)
        case .week: return "\(display.date(bucket.range.start)) – \(display.date(bucket.range.end))"
        case .month: return display.monthName(bucket.range.start, includeYear: true)
        }
    }
}
