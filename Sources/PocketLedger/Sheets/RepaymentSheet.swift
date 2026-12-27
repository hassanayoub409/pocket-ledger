import PocketLedgerCore
import SwiftUI

/// Record (or edit) money paid back against a lending or borrowing record.
struct RepaymentSheet: View {
    let ledger: Ledger
    let display: Display
    let editing: Entry?
    /// Opened from the general "Record a repayment" action rather than a specific record.
    private let choosesRecord: Bool

    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var debtID: UUID?
    @State private var amountText: String
    @State private var date: LocalDate
    @State private var note: String
    @State private var amountError: String?
    @State private var excess: Int64?
    @FocusState private var amountFocused: Bool

    init(ledger: Ledger, display: Display, debtID: UUID?, editing: Entry?) {
        self.ledger = ledger
        self.display = display
        self.editing = editing
        choosesRecord = debtID == nil && editing == nil
        let openDebts = ledger.openDebts(today: display.today)
        _debtID = State(initialValue: debtID ?? openDebts.first?.id)
        _amountText = State(initialValue: editing.map { display.money.editableString($0.amount) } ?? "")
        _date = State(initialValue: editing?.date ?? display.today)
        _note = State(initialValue: editing?.note ?? "")
    }

    private var record: DebtSummary? { debtID.flatMap { ledger.debtSummary($0, today: display.today) } }

    /// What can still be repaid, counting this repayment's own amount when editing.
    private var available: Int64 {
        (record?.outstanding ?? 0) + (editing?.isVoid == false ? editing?.amount ?? 0 : 0)
    }

    private var isLent: Bool { record?.direction == .lent }

    var body: some View {
        SheetFrame(title: editing == nil ? "Record a repayment" : "Edit repayment", subtitle: subtitle, width: 460) {
            if choosesRecord && record != nil {
                debtPicker
            }

            if let record = record {
                summaryCard(record)

                VStack(alignment: .leading, spacing: 8) {
                    AmountField(currency: ledger.currency, text: $amountText, error: amountError, focus: $amountFocused, onSubmit: save)
                    Button("Full amount: \(display.amount(available))") {
                        amountText = display.money.editableString(available)
                    }
                    .buttonStyle(ChipButtonStyle(isSelected: false))
                }

                if let excess = excess, editing == nil {
                    excessOffer(excess, record: record)
                }

                Field(label: "Date") {
                    DayChooser(day: $date, today: display.today)
                }
                Field(label: "Note", hint: "optional") {
                    InsetTextField(placeholder: "e.g. Paid in cash", text: $note, onSubmit: save)
                }
            } else {
                EmptyState(symbol: "checkmark.circle", title: "Nothing to repay",
                           message: "There's no open lending or borrowing right now.")
            }
        } footer: {
            Spacer()
            Button("Cancel") { dismiss() }
                .buttonStyle(SecondaryButtonStyle())
                .keyboardShortcut(.cancelAction)
            Button(editing == nil ? "Save" : "Save Changes", action: save)
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
                .disabled(record == nil)
        }
        .onAppear { DispatchQueue.main.async { amountFocused = true } }
        .onChange(of: amountText) { _ in
            amountError = nil
            excess = nil
        }
        .onChange(of: debtID) { _ in
            amountError = nil
            excess = nil
        }
    }

    private var subtitle: String {
        guard let record = record else { return "Choose the record being paid back." }
        let name = record.person?.name ?? "them"
        return isLent ? "Money \(name) gave back to you." : "Money you gave back to \(name)."
    }

    private var debtPicker: some View {
        Field(label: "Which record?") {
            Picker("Record", selection: $debtID) {
                ForEach(ledger.openDebts(today: display.today)) { debt in
                    Text(label(for: debt)).tag(UUID?.some(debt.id))
                }
            }
            .labelsHidden()
        }
    }

    private func label(for debt: DebtSummary) -> String {
        let name = debt.person?.name ?? "Someone"
        let left = display.amount(debt.outstanding)
        let when = display.date(debt.opening.date)
        return debt.direction == .lent ? "\(name) owes you \(left) (lent \(when))" : "You owe \(name) \(left) (borrowed \(when))"
    }

    private func summaryCard(_ record: DebtSummary) -> some View {
        HStack(spacing: 12) {
            Initials(name: record.person?.name ?? "?", size: 34)
            VStack(alignment: .leading, spacing: 2) {
                let name = record.person?.name ?? "Someone"
                Text(isLent ? "\(name) owes you \(display.amount(available))" : "You owe \(name) \(display.amount(available))")
                    .font(Typography.bodyEmphasis)
                    .foregroundColor(Palette.ink)
                Text("\(isLent ? "Lent" : "Borrowed") \(display.amount(record.original)) on \(display.date(record.opening.date))")
                    .font(Typography.caption)
                    .foregroundColor(Palette.inkSecondary)
            }
            Spacer()
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Palette.surfaceSunken))
    }

    private func excessOffer(_ extra: Int64, record: DebtSummary) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(isLent
                 ? "That's \(display.amount(extra)) more than what's owed. If they really gave you extra, it can be saved separately as money received."
                 : "That's \(display.amount(extra)) more than you owe. If you really paid extra, it can be saved separately as money spent.")
                .font(Typography.body)
                .foregroundColor(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
            Button("Save \(display.amount(available)) as Repayment + \(display.amount(extra)) Separately") {
                save(splitExcess: true)
            }
            .buttonStyle(SecondaryButtonStyle())
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Palette.attentionSoft))
    }

    private func save() { save(splitExcess: false) }

    private func save(splitExcess: Bool) {
        guard let record = record else { return }
        let amount: Int64
        switch AmountParser.parse(amountText, currency: ledger.currency) {
        case .success(let value): amount = value
        case .failure(let failure):
            amountError = failure.localizedDescription
            return
        }

        if amount > available && !splitExcess {
            amountError = "That's more than the \(display.amount(available)) still owed."
            if editing == nil { excess = amount - available }
            return
        }

        let date = self.date
        let note = self.note
        let editing = self.editing
        do {
            try model.commit { ledger in
                if var existing = editing {
                    existing.amount = amount
                    existing.date = date
                    existing.note = note
                    return try ledger.save(existing)
                }
                return try ledger.repay(debtID: record.id, amount: amount, date: date, note: note, splitExcess: splitExcess)
            }
            dismiss()
        } catch {
            amountError = error.localizedDescription
        }
    }
}
