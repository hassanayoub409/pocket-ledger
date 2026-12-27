import PocketLedgerCore
import SwiftUI

/// Full history with search and filters, grouped by day.
struct TransactionsScreen: View {
    let ledger: Ledger
    let display: Display

    @EnvironmentObject private var model: AppModel
    @State private var searchText = ""
    @State private var period: PeriodFilter = .all
    @State private var kindFilter: KindFilter = .all
    @State private var categoryID: UUID?
    @State private var personID: UUID?
    @State private var showsCrossedOut = false
    @State private var customStart = LocalDate.today().startOfMonth
    @State private var customEnd = LocalDate.today()

    private var query: EntryQuery {
        EntryQuery(
            text: searchText,
            kinds: kindFilter.kinds,
            categoryID: categoryID,
            personID: personID,
            range: period.range(today: display.today, calendar: ledger.calendar, custom: DayRange(start: customStart, end: customEnd)),
            includeVoid: showsCrossedOut
        )
    }

    var body: some View {
        let results = ledger.entries(matching: query)
        let groups = Dictionary(grouping: results, by: \.date).sorted { $0.key > $1.key }

        ScreenScroll {
            ScreenHeader(title: "Transactions", subtitle: summary(of: results))
            filterBar
            if results.isEmpty {
                Card { emptyState }
            } else {
                LazyVStack(alignment: .leading, spacing: 16) {
                    ForEach(groups, id: \.key) { day, entries in
                        DayGroup(day: day, entries: entries, ledger: ledger, display: display)
                    }
                }
            }
        }
        .searchable(text: $searchText, placement: .toolbar, prompt: "Search notes, people, categories")
        .onAppear(perform: adoptPersonFilter)
        .onChange(of: model.transactionsPersonID) { _ in adoptPersonFilter() }
    }

    private func adoptPersonFilter() {
        guard let id = model.transactionsPersonID else { return }
        clearFilters()
        personID = id
        model.transactionsPersonID = nil
    }

    private var isFiltered: Bool {
        !searchText.isEmpty || period != .all || kindFilter != .all || categoryID != nil || personID != nil
    }

    private func summary(of results: [Entry]) -> String {
        let active = results.filter { !$0.isVoid }
        let spent = active.filter { $0.kind == .expense }.reduce(0) { $0 + $1.amount }
        let received = active.filter { $0.kind == .income }.reduce(0) { $0 + $1.amount }
        let count = results.count == 1 ? "1 entry" : "\(results.count) entries"
        return "\(count) · \(display.amount(spent)) spent · \(display.amount(received)) received"
    }

    // MARK: Filters

    private var filterBar: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                filterMenu(title: period.title, isActive: period != .all) {
                    ForEach(PeriodFilter.allCases) { option in
                        Button(option.title) { period = option }
                    }
                }
                filterMenu(title: kindFilter.title, isActive: kindFilter != .all) {
                    ForEach(KindFilter.allCases) { option in
                        Button(option.title) {
                            kindFilter = option
                            if !option.allowsCategories { categoryID = nil }
                        }
                    }
                }
                if kindFilter.allowsCategories {
                    filterMenu(title: ledger.category(categoryID)?.name ?? "Any category", isActive: categoryID != nil) {
                        Button("Any category") { categoryID = nil }
                        Divider()
                        ForEach(categoryChoices) { category in
                            Button(category.isActive ? category.name : "\(category.name) (off)") { categoryID = category.id }
                        }
                    }
                }
                if !ledger.people.isEmpty {
                    filterMenu(title: ledger.person(personID)?.name ?? "Anyone", isActive: personID != nil) {
                        Button("Anyone") { personID = nil }
                        Divider()
                        ForEach(ledger.people.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }) { person in
                            Button(person.name) { personID = person.id }
                        }
                    }
                }
                Spacer()
                Toggle("Show crossed out", isOn: $showsCrossedOut)
                    .toggleStyle(.checkbox)
                    .font(Typography.label)
                    .foregroundColor(Palette.inkSecondary)
                if isFiltered {
                    Button("Clear") { clearFilters() }
                        .buttonStyle(.plain)
                        .font(Typography.label)
                        .foregroundColor(Palette.accent)
                }
            }
            if period == .custom {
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
    }

    private var categoryChoices: [LedgerCategory] {
        switch kindFilter {
        case .spent: return ledger.categories(for: .expense, includeInactive: true)
        case .received: return ledger.categories(for: .income, includeInactive: true)
        default: return ledger.categories(for: .expense, includeInactive: true) + ledger.categories(for: .income, includeInactive: true)
        }
    }

    private func filterMenu<Content: View>(title: String, isActive: Bool, @ViewBuilder content: () -> Content) -> some View {
        Menu(content: content) {
            Text(title)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .font(Typography.label)
        .padding(.horizontal, 10)
        .frame(height: 26)
        .background(Capsule().fill(isActive ? Palette.accentSoft : Palette.surface))
        .overlay(Capsule().strokeBorder(isActive ? Palette.accent.opacity(0.4) : Palette.hairline))
    }

    private func clearFilters() {
        searchText = ""
        period = .all
        kindFilter = .all
        categoryID = nil
        personID = nil
    }

    @ViewBuilder private var emptyState: some View {
        if ledger.entries.isEmpty {
            EmptyState(symbol: "list.bullet.rectangle", title: "No transactions yet",
                       message: "Everything you record shows up here, newest first.") {
                Button("Add Money Spent") { model.sheet = .newEntry(.expense) }
                    .buttonStyle(PrimaryButtonStyle())
            }
        } else {
            EmptyState(symbol: "magnifyingglass", title: "Nothing matches",
                       message: "No transactions were found for these filters. Try a different period or clear the search.") {
                Button("Clear Filters") { clearFilters() }
                    .buttonStyle(SecondaryButtonStyle())
            }
        }
    }
}

/// One day's entries under a heading with the day's net effect.
private struct DayGroup: View {
    let day: LocalDate
    let entries: [Entry]
    let ledger: Ledger
    let display: Display

    var body: some View {
        let net = entries.filter { !$0.isVoid }.reduce(0) { $0 + $1.balanceImpact }
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(display.dayHeading(day))
                    .font(Typography.label)
                    .foregroundColor(Palette.inkSecondary)
                Spacer()
                Text(display.amount(net, sign: .always))
                    .font(Typography.label)
                    .monospacedDigit()
                    .foregroundColor(Palette.inkTertiary)
                    .accessibilityLabel("Net for the day \(display.amount(net, sign: .always))")
            }
            .padding(.horizontal, 4)
            Card(padding: 4) {
                VStack(spacing: 0) {
                    ForEach(entries) { entry in
                        EntryRow(entry: entry, ledger: ledger, display: display, showsDate: false)
                    }
                }
            }
        }
    }
}

private enum PeriodFilter: String, CaseIterable, Identifiable {
    case all, thisWeek, thisMonth, lastMonth, thisYear, custom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return "All time"
        case .thisWeek: return "This week"
        case .thisMonth: return "This month"
        case .lastMonth: return "Last month"
        case .thisYear: return "This year"
        case .custom: return "Custom dates…"
        }
    }

    func range(today: LocalDate, calendar: Calendar, custom: DayRange) -> DayRange? {
        switch self {
        case .all: return nil
        case .thisWeek: return Period.thisWeek.range(today: today, calendar: calendar)
        case .thisMonth: return Period.thisMonth.range(today: today, calendar: calendar)
        case .lastMonth: return Period.lastMonth.range(today: today, calendar: calendar)
        case .thisYear: return Period.thisYear.range(today: today, calendar: calendar)
        case .custom: return custom
        }
    }
}

private enum KindFilter: String, CaseIterable, Identifiable {
    case all, spent, received, paidBack, lendingAndBorrowing, corrections

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return "All types"
        case .spent: return "Spent"
        case .received: return "Received"
        case .paidBack: return "Paid back to you"
        case .lendingAndBorrowing: return "Lending & borrowing"
        case .corrections: return "Balance corrections"
        }
    }

    var kinds: Set<EntryKind> {
        switch self {
        case .all: return []
        case .spent: return [.expense]
        case .received: return [.income]
        case .paidBack: return [.reimbursement]
        case .lendingAndBorrowing: return [.lend, .borrow, .repaymentReceived, .repaymentMade]
        case .corrections: return [.adjustment]
        }
    }

    var allowsCategories: Bool { self == .all || self == .spent || self == .received }
}
