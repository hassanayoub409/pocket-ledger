import PocketLedgerCore
import SwiftUI

/// The home screen: how much you have, what moved this month, and who owes whom.
struct OverviewScreen: View {
    let ledger: Ledger
    let display: Display
    @EnvironmentObject private var model: AppModel

    private var month: DayRange { Period.thisMonth.range(today: display.today, calendar: ledger.calendar) }
    private var totals: PeriodTotals { ledger.totals(in: month) }

    var body: some View {
        ScreenScroll {
            BalanceHero(balance: ledger.balance(), display: display, startDate: ledger.settings.startDate)

            quickActions

            VStack(alignment: .leading, spacing: 10) {
                Text("This month · \(display.monthName(display.today))")
                    .font(Typography.label)
                    .foregroundColor(Palette.inkSecondary)
                HStack(spacing: 12) {
                    SummaryTile(kind: .expense, label: "Spent", value: totals.spent, display: display,
                                note: totals.reimbursed > 0 ? "\(display.amount(totals.reimbursed)) paid back to you" : nil)
                    SummaryTile(kind: .income, label: "Received", value: totals.received, display: display)
                    SummaryTile(kind: .lend, label: "Owed to you", value: ledger.owedToYou, display: display,
                                note: "Not spending") { model.show(.people) }
                    SummaryTile(kind: .borrow, label: "You owe others", value: ledger.youOwe, display: display,
                                note: "Not income") { model.show(.people) }
                }
            }

            let due = ledger.dueSoon(within: 7, today: display.today)
            if !due.isEmpty {
                DueSoonCard(debts: due, display: display)
            }

            recentActivity
        }
    }

    private var quickActions: some View {
        HStack(spacing: 12) {
            QuickActionButton(kind: .expense, title: "Spent", hint: "Paid for it") { model.sheet = .newEntry(.expense) }
            QuickActionButton(kind: .income, title: "Received", hint: "Got money") { model.sheet = .newEntry(.income) }
            QuickActionButton(kind: .lend, title: "Lent", hint: "To get back") { model.sheet = .newEntry(.lend) }
            QuickActionButton(kind: .borrow, title: "Borrowed", hint: "To pay back") { model.sheet = .newEntry(.borrow) }
        }
    }

    private var recentActivity: some View {
        Card(padding: 8) {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Recent activity")
                        .font(Typography.cardTitle)
                        .foregroundColor(Palette.ink)
                    Spacer()
                    if !ledger.entries.isEmpty {
                        Button("See all") { model.show(.transactions) }
                            .buttonStyle(.plain)
                            .font(Typography.label)
                            .foregroundColor(Palette.accent)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 12)
                .padding(.bottom, 6)

                let recent = Array(ledger.activeEntries.prefix(8))
                if recent.isEmpty {
                    EmptyState(
                        symbol: "square.and.pencil",
                        title: "Nothing recorded yet",
                        message: "Add your first expense or money received. It takes a few seconds, and your balance updates straight away."
                    ) {
                        HStack {
                            Button("Add Money Spent") { model.sheet = .newEntry(.expense) }
                                .buttonStyle(PrimaryButtonStyle())
                            Button("Add Money Received") { model.sheet = .newEntry(.income) }
                                .buttonStyle(SecondaryButtonStyle())
                        }
                    }
                } else {
                    ForEach(recent) { entry in
                        EntryRow(entry: entry, ledger: ledger, display: display)
                    }
                }
            }
        }
    }
}

private struct BalanceHero: View {
    let balance: Int64
    let display: Display
    let startDate: LocalDate
    @EnvironmentObject private var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text("Money you have")
                    .font(Typography.bodyEmphasis)
                    .foregroundColor(Palette.inkSecondary)
                Spacer()
                Button {
                    model.sheet = .correctBalance
                } label: {
                    Label("Doesn't match?", systemImage: "slider.horizontal.3")
                        .font(Typography.label)
                }
                .buttonStyle(.plain)
                .foregroundColor(Palette.inkSecondary)
                .help("Correct your balance to match the money you really have")
            }
            Text(display.amount(balance))
                .font(Typography.hero)
                .foregroundColor(balance < 0 ? Palette.attention : Palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .accessibilityLabel("Money you have: \(display.amount(balance))")
            Text(balance < 0
                 ? "You've recorded more going out than coming in. If that's not right, correct your balance."
                 : "Cash, bank and wallets together, counted since \(display.date(startDate, includeYear: true)).")
                .font(Typography.body)
                .foregroundColor(Palette.inkSecondary)
        }
        .padding(.top, 8)
    }
}

/// One of the four month-at-a-glance figures.
private struct SummaryTile: View {
    let kind: EntryKind
    let label: String
    let value: Int64
    let display: Display
    var note: String?
    var action: (() -> Void)?
    @State private var isHovering = false

    var body: some View {
        let content = VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                KindBadge(kind: kind, size: 22)
                Text(label)
                    .font(Typography.label)
                    .foregroundColor(Palette.inkSecondary)
                    .lineLimit(1)
            }
            Text(display.amount(value))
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
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(isHovering ? Palette.surfaceHover : Palette.surface))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Palette.hairline))
        .accessibilityElement(children: .combine)

        if let action = action {
            Button(action: action) { content.contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .onHover { isHovering = $0 }
        } else {
            content
        }
    }
}

/// Lending and borrowing that's overdue or due within a week.
private struct DueSoonCard: View {
    let debts: [DebtSummary]
    let display: Display
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Card(padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                Label("Coming up", systemImage: "calendar.badge.clock")
                    .font(Typography.cardTitle)
                    .foregroundColor(Palette.ink)
                ForEach(debts) { debt in
                    Button {
                        model.showPerson(debt.opening.personID)
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: debt.isOverdue ? "exclamationmark.circle.fill" : "clock")
                                .foregroundColor(debt.isOverdue ? Palette.attention : Palette.inkSecondary)
                            Text(sentence(for: debt))
                                .font(Typography.body)
                                .foregroundColor(Palette.ink)
                            Spacer()
                            Tag(text: display.dueDescription(daysUntilDue: debt.daysUntilDue ?? 0),
                                foreground: debt.isOverdue ? Palette.attention : Palette.inkSecondary,
                                background: debt.isOverdue ? Palette.attentionSoft : Palette.surfaceSunken)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func sentence(for debt: DebtSummary) -> String {
        let name = debt.person?.name ?? "Someone"
        let amount = display.amount(debt.outstanding)
        return debt.direction == .lent ? "\(name) owes you \(amount)" : "You owe \(name) \(amount)"
    }
}
