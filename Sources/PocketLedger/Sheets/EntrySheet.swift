import PocketLedgerCore
import SwiftUI

/// Add or edit money spent, received, lent or borrowed.
///
/// Field order follows the specification: amount (focused), then category or
/// person, then description, then date. Nothing asks which account it came from.
struct EntrySheet: View {
    let ledger: Ledger
    let display: Display
    let editing: Entry?

    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var kind: EntryKind
    @State private var amountText: String
    @State private var categoryID: UUID?
    @State private var note: String
    @State private var date: LocalDate
    @State private var personName: String
    @State private var hasDueDate: Bool
    @State private var dueDate: LocalDate
    @State private var reimbursesID: UUID?
    @State private var amountError: String?
    @State private var formError: String?
    @FocusState private var amountFocused: Bool

    init(ledger: Ledger, display: Display, editing: Entry?, initialKind: EntryKind, personName: String = "") {
        self.ledger = ledger
        self.display = display
        self.editing = editing
        let formatter = display.money
        _kind = State(initialValue: editing?.kind ?? initialKind)
        _amountText = State(initialValue: editing.map { formatter.editableString($0.amount) } ?? "")
        _categoryID = State(initialValue: editing?.categoryID)
        _note = State(initialValue: editing?.note ?? "")
        _date = State(initialValue: editing?.date ?? display.today)
        _personName = State(initialValue: personName)
        _hasDueDate = State(initialValue: editing?.dueDate != nil)
        _dueDate = State(initialValue: editing?.dueDate ?? display.today.adding(days: 14))
        _reimbursesID = State(initialValue: editing?.reimbursesID)
    }

    private enum Mode: String, CaseIterable, Identifiable {
        case spent = "Spent", received = "Received", lent = "Lent", borrowed = "Borrowed"
        var id: String { rawValue }
    }

    private var mode: Binding<Mode> {
        Binding(
            get: {
                switch kind {
                case .income, .reimbursement: return .received
                case .lend: return .lent
                case .borrow: return .borrowed
                default: return .spent
                }
            },
            set: { newMode in
                switch newMode {
                case .spent: kind = .expense
                case .received: kind = .income
                case .lent: kind = .lend
                case .borrowed: kind = .borrow
                }
                categoryID = nil
                formError = nil
            }
        )
    }

    /// A loan with repayments can't flip direction, so its type is fixed.
    private var canChangeKind: Bool {
        guard let editing = editing else { return true }
        return !(editing.kind.opensDebt && !ledger.repayments(of: editing.id, includeVoid: true).isEmpty)
    }

    private var title: String {
        if editing != nil { return "Edit \(kind.actionTitle.lowercased())" }
        return kind.actionTitle
    }

    private var subtitle: String {
        switch kind {
        case .expense: return "Money you paid for something."
        case .income: return "Money you got, like an allowance, salary or a gift."
        case .reimbursement: return "Money someone gave you to cover something you'd paid for. It isn't counted as income."
        case .lend: return "Money you gave someone and expect back. It isn't counted as spending."
        case .borrow: return "Money someone gave you that you'll return. It isn't counted as income."
        default: return ""
        }
    }

    var body: some View {
        SheetFrame(title: title, subtitle: subtitle, width: 500) {
            if canChangeKind {
                Picker("Type", selection: mode) {
                    ForEach(Mode.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            AmountField(currency: ledger.currency, text: $amountText, error: amountError, focus: $amountFocused, onSubmit: save)

            if kind.opensDebt {
                Field(label: kind == .lend ? "Who did you lend to?" : "Who did you borrow from?") {
                    PersonNameField(name: $personName, people: ledger.people, onSubmit: save)
                }
            }

            if kind.usesCategory {
                let categoryKind: CategoryKind = kind == .expense ? .expense : .income
                Field(label: "Category", hint: "optional") {
                    CategoryGrid(categories: categoryOptions(categoryKind), selection: $categoryID,
                                 tint: kind == .expense ? Palette.moneyOut : Palette.moneyIn)
                }
            }

            if kind == .income || kind == .reimbursement {
                reimbursementOptions
            }

            Field(label: kind.opensDebt ? "Note" : "What was it for?", hint: "optional") {
                InsetTextField(placeholder: notePlaceholder, text: $note, onSubmit: save)
            }

            Field(label: "Date") {
                DayChooser(day: $date, today: display.today)
                if date < ledger.settings.startDate {
                    Text("This is before you started counting (\(display.date(ledger.settings.startDate, includeYear: true))). It will still change your balance.")
                        .font(Typography.caption)
                        .foregroundColor(Palette.inkTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if kind.opensDebt {
                VStack(alignment: .leading, spacing: 8) {
                    Toggle(kind == .lend ? "Expect it back by a date" : "Plan to pay it back by a date", isOn: $hasDueDate)
                        .toggleStyle(.checkbox)
                        .font(Typography.body)
                    if hasDueDate {
                        DatePicker("Due date", selection: $dueDate.asDate, displayedComponents: .date)
                            .labelsHidden()
                            .datePickerStyle(.field)
                            .frame(width: 118)
                    }
                }
            }

            FormError(message: formError)
        } footer: {
            if let editing = editing {
                Button("Delete…") {
                    dismiss()
                    model.requestDelete(editing.id)
                }
                .buttonStyle(.plain)
                .foregroundColor(Palette.attention)
            }
            Spacer()
            Button("Cancel") { dismiss() }
                .buttonStyle(SecondaryButtonStyle())
                .keyboardShortcut(.cancelAction)
            Button(editing == nil ? "Save" : "Save Changes", action: save)
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
        }
        .onAppear { DispatchQueue.main.async { amountFocused = true } }
        .onChange(of: amountText) { _ in amountError = nil }
    }

    // MARK: Pieces

    private func categoryOptions(_ categoryKind: CategoryKind) -> [LedgerCategory] {
        var options = ledger.categories(for: categoryKind)
        // Keep a turned-off category visible on the entry that already uses it.
        if let current = ledger.category(categoryID), !current.isActive, current.kind == categoryKind {
            options.append(current)
        }
        return options
    }

    private var notePlaceholder: String {
        switch kind {
        case .expense: return "e.g. Lunch with friends"
        case .income: return "e.g. Monthly allowance"
        case .reimbursement: return "e.g. Sara's share of dinner"
        default: return "e.g. For the concert tickets"
        }
    }

    private var recentExpenses: [Entry] {
        let cutoff = display.today.adding(days: -120)
        var expenses = ledger.activeEntries.filter { $0.kind == .expense && $0.date >= cutoff }.prefix(60).map { $0 }
        if let linked = ledger.entry(reimbursesID), !expenses.contains(linked) { expenses.insert(linked, at: 0) }
        return expenses
    }

    private var reimbursementOptions: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle("This pays me back for something I bought", isOn: Binding(
                get: { kind == .reimbursement },
                set: { isOn in
                    kind = isOn ? .reimbursement : .income
                    categoryID = nil
                    if !isOn { reimbursesID = nil }
                }
            ))
            .toggleStyle(.checkbox)
            .font(Typography.body)

            if kind == .reimbursement && !recentExpenses.isEmpty {
                Picker("For", selection: $reimbursesID) {
                    Text("Not linked to a purchase").tag(UUID?.none)
                    Divider()
                    ForEach(recentExpenses) { expense in
                        Text("\(ledger.title(for: expense)) · \(display.amount(expense.amount)) · \(display.date(expense.date))")
                            .tag(UUID?.some(expense.id))
                    }
                }
                .frame(maxWidth: 380)
                Text("Linking is optional. The original purchase keeps its amount; Insights shows what you spent after money paid back.")
                    .font(Typography.caption)
                    .foregroundColor(Palette.inkTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: Saving

    private func save() {
        formError = nil
        let amount: Int64
        switch AmountParser.parse(amountText, currency: ledger.currency) {
        case .success(let value): amount = value
        case .failure(let failure):
            amountError = failure.localizedDescription
            amountFocused = true
            return
        }

        let kind = self.kind
        let note = self.note
        let date = self.date
        let categoryID = kind.usesCategory ? self.categoryID : nil
        let dueDate = kind.opensDebt && hasDueDate ? self.dueDate : nil
        let reimbursesID = kind == .reimbursement ? self.reimbursesID : nil
        let personName = self.personName
        let editing = self.editing

        do {
            try model.commit { ledger in
                var changes = ChangeSet()
                var working = ledger
                var personID: UUID?
                if kind.opensDebt {
                    let resolved = try ledger.resolvePerson(named: personName)
                    changes = resolved.changes
                    personID = resolved.person.id
                    working = ledger.applying(resolved.changes)
                }

                var entry = editing ?? Entry(kind: kind, amount: amount, date: date)
                entry.kind = kind
                entry.amount = amount
                entry.date = date
                entry.categoryID = categoryID
                entry.personID = personID
                entry.dueDate = dueDate
                entry.reimbursesID = reimbursesID
                entry.note = note
                return changes.merging(try working.save(entry))
            }
            dismiss()
        } catch {
            formError = error.localizedDescription
        }
    }
}
