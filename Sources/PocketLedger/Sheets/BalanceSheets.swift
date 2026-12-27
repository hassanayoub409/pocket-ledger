import PocketLedgerCore
import SwiftUI

/// "My real money doesn't match" — records the difference as a correction.
struct CorrectBalanceSheet: View {
    let ledger: Ledger
    let display: Display

    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var amountText = ""
    @State private var note = ""
    @State private var error: String?
    @FocusState private var amountFocused: Bool

    private var current: Int64 { ledger.balance() }

    private var proposed: Int64? {
        if case .success(let value) = AmountParser.parse(amountText, currency: ledger.currency) { return value }
        return nil
    }

    var body: some View {
        SheetFrame(
            title: "Correct your balance",
            subtitle: "Pocket Ledger says you have \(display.amount(current)). If you've counted your cash, bank and wallets and the real total is different, enter it here.",
            width: 460
        ) {
            Field(label: "How much do you really have?") {
                AmountField(currency: ledger.currency, text: $amountText, error: error, focus: $amountFocused, onSubmit: save)
            }

            if let proposed = proposed, proposed != current {
                let difference = proposed - current
                Label {
                    Text("A correction of \(display.amount(difference, sign: .always)) will be recorded for today. It won't count as spending or income.")
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "info.circle")
                }
                .font(Typography.body)
                .foregroundColor(Palette.inkSecondary)
            }

            Field(label: "Note", hint: "optional") {
                InsetTextField(placeholder: "e.g. Forgot to record some small purchases", text: $note, onSubmit: save)
            }
        } footer: {
            Spacer()
            Button("Cancel") { dismiss() }
                .buttonStyle(SecondaryButtonStyle())
                .keyboardShortcut(.cancelAction)
            Button("Record Correction", action: save)
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
        }
        .onAppear { DispatchQueue.main.async { amountFocused = true } }
        .onChange(of: amountText) { _ in error = nil }
    }

    private func save() {
        let text = amountText.trimmingCharacters(in: .whitespaces)
        let actual: Int64
        switch AmountParser.parse(text, currency: ledger.currency) {
        case .success(let value): actual = value
        case .failure(.notPositive) where Double(text) == 0: actual = 0
        case .failure(let failure):
            error = failure.localizedDescription
            return
        }
        let note = self.note
        let today = display.today
        do {
            try model.commit { try $0.correctBalance(to: actual, on: today, note: note) }
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}

/// Edits the opening balance and the day counting started.
struct StartingBalanceSheet: View {
    let ledger: Ledger
    let display: Display

    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var amountText: String
    @State private var isNegative: Bool
    @State private var startDate: LocalDate
    @State private var error: String?
    @FocusState private var amountFocused: Bool

    init(ledger: Ledger, display: Display) {
        self.ledger = ledger
        self.display = display
        let opening = ledger.settings.openingBalance
        _amountText = State(initialValue: opening == 0 ? "" : display.money.editableString(abs(opening)))
        _isNegative = State(initialValue: opening < 0)
        _startDate = State(initialValue: ledger.settings.startDate)
    }

    var body: some View {
        SheetFrame(
            title: "Starting balance",
            subtitle: "The money you had when you started using Pocket Ledger. Changing it shifts your balance by the same amount, everywhere.",
            width: 460
        ) {
            Field(label: "Amount you started with") {
                AmountField(currency: ledger.currency, text: $amountText, error: error, focus: $amountFocused, onSubmit: save)
                Toggle("I started in debt (a negative amount)", isOn: $isNegative)
                    .toggleStyle(.checkbox)
                    .font(Typography.body)
            }
            Field(label: "Started counting on") {
                DatePicker("Start date", selection: $startDate.asDate, displayedComponents: .date)
                    .labelsHidden()
                    .datePickerStyle(.field)
                    .frame(width: 130)
            }
        } footer: {
            Spacer()
            Button("Cancel") { dismiss() }
                .buttonStyle(SecondaryButtonStyle())
                .keyboardShortcut(.cancelAction)
            Button("Save Changes", action: save)
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
        }
        .onAppear { DispatchQueue.main.async { amountFocused = true } }
        .onChange(of: amountText) { _ in error = nil }
    }

    private func save() {
        let text = amountText.trimmingCharacters(in: .whitespaces)
        var amount: Int64 = 0
        if !text.isEmpty {
            switch AmountParser.parse(text, currency: ledger.currency) {
            case .success(let value): amount = value
            case .failure(.notPositive) where Double(text) == 0: amount = 0
            case .failure(let failure):
                error = failure.localizedDescription
                return
            }
        }
        var settings = ledger.settings
        settings.openingBalance = isNegative ? -amount : amount
        settings.startDate = startDate
        do {
            try model.commit { try $0.update(settings) }
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
