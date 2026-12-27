import PocketLedgerCore
import SwiftUI

/// One transaction in a list: kind icon, title, details, and signed amount.
struct EntryRow: View {
    let entry: Entry
    let ledger: Ledger
    let display: Display
    var showsDate = true

    @EnvironmentObject private var model: AppModel
    @State private var isHovering = false

    var body: some View {
        Button {
            open()
        } label: {
            HStack(spacing: 12) {
                KindBadge(kind: entry.kind, isMuted: entry.isVoid)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(ledger.title(for: entry))
                            .font(Typography.bodyEmphasis)
                            .foregroundColor(entry.isVoid ? Palette.inkTertiary : Palette.ink)
                            .strikethrough(entry.isVoid)
                            .lineLimit(1)
                        if entry.isVoid {
                            Tag(text: "Crossed out")
                        }
                    }
                    Text(details)
                        .font(Typography.caption)
                        .foregroundColor(Palette.inkSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 12)
                ImpactText(amount: entry.balanceImpact, display: display, isMuted: entry.isVoid)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isHovering ? Palette.surfaceHover : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .contextMenu { EntryActions(entry: entry, ledger: ledger) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityHint("Opens the entry for editing")
    }

    private var details: String {
        var parts = [entry.kind.label]
        if let category = ledger.category(entry.categoryID) {
            parts.append(category.name)
        }
        if entry.kind.opensDebt, let summary = ledger.debtSummary(entry.id, today: display.today) {
            switch summary.state {
            case .settled: parts.append("Settled")
            case .open: parts.append("\(display.amount(summary.outstanding)) left")
            case .cancelled: break
            }
        }
        if !entry.trimmedNote.isEmpty && entry.kind.involvesPerson {
            parts.append(entry.trimmedNote)
        }
        if showsDate { parts.append(display.date(entry.date)) }
        return parts.joined(separator: " · ")
    }

    private var accessibilityText: String {
        let state = entry.isVoid ? ", crossed out" : ""
        return "\(ledger.title(for: entry)), \(details), \(display.amount(entry.balanceImpact, sign: .always))\(state)"
    }

    private func open() {
        switch entry.kind {
        case .repaymentReceived, .repaymentMade:
            model.sheet = .editRepayment(entry.id)
        case .adjustment:
            model.sheet = nil
        default:
            model.sheet = .editEntry(entry.id)
        }
    }
}

/// The actions available on an entry, shared by context menus and sheets.
struct EntryActions: View {
    let entry: Entry
    let ledger: Ledger
    @EnvironmentObject private var model: AppModel

    var body: some View {
        if !entry.isVoid && entry.kind != .adjustment {
            Button("Edit…") {
                model.sheet = entry.kind.isRepayment ? .editRepayment(entry.id) : .editEntry(entry.id)
            }
        }
        if entry.kind.opensDebt && !entry.isVoid, let summary = ledger.debtSummary(entry.id), summary.state == .open {
            Button(entry.kind == .lend ? "Record Money Paid Back…" : "Record Repayment…") {
                model.sheet = .repay(debtID: entry.id)
            }
        }
        if entry.kind.involvesPerson, let personID = entry.personID {
            Button("Show \(ledger.person(personID)?.name ?? "Person")") { model.showPerson(personID) }
        }
        Divider()
        if entry.isVoid {
            Button("Bring Back") { model.bringBack(entry.id) }
        } else {
            Button(entry.kind.opensDebt ? "Cross Out (with Repayments)" : "Cross Out") { model.crossOut(entry.id) }
        }
        Button("Delete…") { model.requestDelete(entry.id) }
    }
}
