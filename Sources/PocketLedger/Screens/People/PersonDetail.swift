import PocketLedgerCore
import SwiftUI

struct PersonDetail: View {
    let summary: PersonSummary
    let ledger: Ledger
    let display: Display
    @EnvironmentObject private var model: AppModel
    @State private var showsHistory = false

    private var person: Person { summary.person }

    var body: some View {
        ScreenScroll {
            header
            balances

            if !summary.openRecords.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Still open")
                        .font(Typography.label)
                        .foregroundColor(Palette.inkSecondary)
                    ForEach(summary.openRecords) { record in
                        DebtCard(record: record, display: display)
                    }
                }
            }

            let closed = summary.settledRecords + summary.cancelledRecords
            if !closed.isEmpty {
                DisclosureGroup(isExpanded: $showsHistory) {
                    VStack(spacing: 10) {
                        ForEach(closed) { record in
                            DebtCard(record: record, display: display)
                        }
                    }
                    .padding(.top, 10)
                } label: {
                    Text("Settled and crossed out (\(closed.count))")
                        .font(Typography.label)
                        .foregroundColor(Palette.inkSecondary)
                }
            }
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 14) {
            Initials(name: person.name, size: 48)
            VStack(alignment: .leading, spacing: 3) {
                Text(person.name)
                    .font(Typography.screenTitle)
                    .foregroundColor(Palette.ink)
                if !person.note.isEmpty {
                    Text(person.note)
                        .font(Typography.body)
                        .foregroundColor(Palette.inkSecondary)
                }
            }
            Spacer()
            Menu {
                Button("Rename or Add Note…") { model.sheet = .editPerson(person.id) }
                Button("Show All Their Transactions") { model.showTransactions(for: person.id) }
                Divider()
                if summary.records.isEmpty {
                    Button("Delete Person") { model.perform { try $0.deletePerson(person.id) } }
                } else {
                    Button(person.isArchived ? "Unarchive" : "Archive") {
                        var updated = person
                        updated.isArchived.toggle()
                        model.perform { try $0.update(updated) }
                    }
                    .disabled(!summary.isSettledUp && !person.isArchived)
                }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("More actions")
        }
    }

    private var balances: some View {
        HStack(spacing: 12) {
            if summary.isSettledUp {
                Card(padding: 16) {
                    Label("You're all settled up with \(person.name).", systemImage: "checkmark.circle")
                        .font(Typography.bodyEmphasis)
                        .foregroundColor(Palette.ink)
                }
            } else {
                if summary.owesYou > 0 {
                    balanceTile(kind: .lend, label: "\(person.name) owes you", amount: summary.owesYou)
                }
                if summary.youOwe > 0 {
                    balanceTile(kind: .borrow, label: "You owe \(person.name)", amount: summary.youOwe)
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                Button { startNew(.lend) } label: { Text("Lend More…").frame(maxWidth: .infinity) }
                    .buttonStyle(SecondaryButtonStyle())
                Button { startNew(.borrow) } label: { Text("Borrow…").frame(maxWidth: .infinity) }
                    .buttonStyle(SecondaryButtonStyle())
            }
            .frame(width: 120)
        }
    }

    private func balanceTile(kind: EntryKind, label: String, amount: Int64) -> some View {
        Card(padding: 16) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    KindBadge(kind: kind, size: 22)
                    Text(label)
                        .font(Typography.label)
                        .foregroundColor(Palette.inkSecondary)
                }
                Text(display.amount(amount))
                    .font(Typography.figure)
                    .foregroundColor(Palette.ink)
            }
        }
    }

    private func startNew(_ kind: EntryKind) {
        model.sheet = .newEntry(kind, person: person.name)
    }
}

/// One lending or borrowing record with its repayments.
struct DebtCard: View {
    let record: DebtSummary
    let display: Display
    @EnvironmentObject private var model: AppModel

    private var isLent: Bool { record.direction == .lent }
    private var isOpen: Bool { record.state == .open }

    var body: some View {
        Card(padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 12) {
                    KindBadge(kind: record.opening.kind, isMuted: record.state == .cancelled)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(isLent ? "You lent" : "You borrowed") \(display.amount(record.original))")
                            .font(Typography.bodyEmphasis)
                            .foregroundColor(record.state == .cancelled ? Palette.inkTertiary : Palette.ink)
                            .strikethrough(record.state == .cancelled)
                        Text(subtitle)
                            .font(Typography.caption)
                            .foregroundColor(Palette.inkSecondary)
                    }
                    Spacer()
                    stateTag
                }

                if record.state != .cancelled {
                    VStack(alignment: .leading, spacing: 6) {
                        ProgressBar(progress: record.progress,
                                    fill: isLent ? Palette.owedToYou : Palette.youOwe,
                                    track: isLent ? Palette.owedToYouSoft : Palette.youOweSoft)
                        HStack {
                            Text("\(display.amount(record.repaid)) paid back")
                            Spacer()
                            if isOpen { Text("\(display.amount(record.outstanding)) left").fontWeight(.semibold) }
                        }
                        .font(Typography.label)
                        .monospacedDigit()
                        .foregroundColor(Palette.inkSecondary)
                    }
                }

                if !record.repayments.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(record.repayments) { repayment in
                            HStack {
                                Image(systemName: repayment.kind.symbol)
                                    .font(.system(size: 11))
                                    .foregroundColor(Palette.inkTertiary)
                                Text(display.date(repayment.date))
                                if !repayment.trimmedNote.isEmpty {
                                    Text("· \(repayment.trimmedNote)").lineLimit(1)
                                }
                                Spacer()
                                Text(display.amount(repayment.amount)).monospacedDigit()
                            }
                            .font(Typography.caption)
                            .foregroundColor(Palette.inkSecondary)
                            .padding(.vertical, 5)
                            .contentShape(Rectangle())
                            .contextMenu {
                                Button("Edit…") { model.sheet = .editRepayment(repayment.id) }
                                Button("Cross Out") { model.crossOut(repayment.id) }
                                Button("Delete…") { model.requestDelete(repayment.id) }
                            }
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Palette.surfaceSunken))
                }

                HStack(spacing: 8) {
                    if isOpen {
                        Button(isLent ? "They Paid Me Back…" : "I Paid Back…") {
                            model.sheet = .repay(debtID: record.id)
                        }
                        .buttonStyle(PrimaryButtonStyle())
                    }
                    if record.state != .cancelled {
                        Button("Edit…") { model.sheet = .editEntry(record.id) }
                            .buttonStyle(SecondaryButtonStyle())
                    }
                    Spacer()
                    Menu {
                        if record.state == .cancelled {
                            Button("Bring Back") { model.bringBack(record.id) }
                        } else {
                            Button("Cross Out (with Repayments)") { model.crossOut(record.id) }
                        }
                        Button("Delete…") { model.requestDelete(record.id) }
                    } label: {
                        Image(systemName: "ellipsis")
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .help("More actions")
                }
            }
        }
    }

    private var subtitle: String {
        var parts = [display.date(record.opening.date)]
        if let due = record.opening.dueDate { parts.append("back by \(display.date(due))") }
        if !record.opening.trimmedNote.isEmpty { parts.append(record.opening.trimmedNote) }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder private var stateTag: some View {
        switch record.state {
        case .settled:
            Tag(text: "Settled", symbol: "checkmark", foreground: Palette.accent, background: Palette.accentSoft)
        case .cancelled:
            Tag(text: "Crossed out")
        case .open:
            if let days = record.daysUntilDue {
                Tag(text: display.dueDescription(daysUntilDue: days),
                    symbol: record.isOverdue ? "exclamationmark" : "clock",
                    foreground: record.isOverdue ? Palette.attention : Palette.inkSecondary,
                    background: record.isOverdue ? Palette.attentionSoft : Palette.surfaceSunken)
            }
        }
    }
}
