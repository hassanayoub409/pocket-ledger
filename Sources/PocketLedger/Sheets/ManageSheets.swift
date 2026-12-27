import PocketLedgerCore
import SwiftUI

/// Rename a person or add a note about them.
struct PersonSheet: View {
    let ledger: Ledger
    let person: Person?

    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var note: String
    @State private var error: String?

    init(ledger: Ledger, person: Person?) {
        self.ledger = ledger
        self.person = person
        _name = State(initialValue: person?.name ?? "")
        _note = State(initialValue: person?.note ?? "")
    }

    var body: some View {
        SheetFrame(title: "Edit person", subtitle: "The name is used everywhere this person appears.", width: 420) {
            Field(label: "Name") { InsetTextField(placeholder: "Name", text: $name, onSubmit: save) }
            Field(label: "Note", hint: "optional") { InsetTextField(placeholder: "e.g. Cousin, university friend", text: $note, onSubmit: save) }
            FormError(message: error)
        } footer: {
            Spacer()
            Button("Cancel") { dismiss() }
                .buttonStyle(SecondaryButtonStyle())
                .keyboardShortcut(.cancelAction)
            Button("Save Changes", action: save)
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
        }
    }

    private func save() {
        guard var updated = person else { return dismiss() }
        updated.name = name
        updated.note = note
        do {
            try model.commit { try $0.update(updated) }
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}

/// Add or rename a category and choose its icon.
struct CategorySheet: View {
    let ledger: Ledger
    let category: LedgerCategory?
    let kind: CategoryKind

    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var icon: String
    @State private var error: String?

    init(ledger: Ledger, category: LedgerCategory?, kind: CategoryKind) {
        self.ledger = ledger
        self.category = category
        self.kind = category?.kind ?? kind
        _name = State(initialValue: category?.name ?? "")
        _icon = State(initialValue: category?.icon ?? "ellipsis.circle")
    }

    private let columns = [GridItem(.adaptive(minimum: 34), spacing: 6)]

    var body: some View {
        SheetFrame(
            title: category == nil ? (kind == .expense ? "New spending category" : "New income category") : "Edit category",
            width: 440
        ) {
            Field(label: "Name") { InsetTextField(placeholder: kind == .expense ? "e.g. Coffee" : "e.g. Freelance", text: $name, onSubmit: save) }
            Field(label: "Icon") {
                LazyVGrid(columns: columns, alignment: .leading, spacing: 6) {
                    ForEach(LedgerCategory.iconChoices, id: \.self) { symbol in
                        Button {
                            icon = symbol
                        } label: {
                            Image(systemName: symbol)
                                .font(.system(size: 13))
                                .foregroundColor(icon == symbol ? Palette.onAccent : Palette.ink)
                                .frame(width: 32, height: 32)
                                .background(RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(icon == symbol ? Palette.accent : Palette.surfaceSunken))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(symbol.replacingOccurrences(of: ".", with: " "))
                    }
                }
            }
            FormError(message: error)
        } footer: {
            Spacer()
            Button("Cancel") { dismiss() }
                .buttonStyle(SecondaryButtonStyle())
                .keyboardShortcut(.cancelAction)
            Button(category == nil ? "Add Category" : "Save Changes", action: save)
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
        }
    }

    private func save() {
        var updated = category ?? LedgerCategory(name: name, kind: kind, icon: icon, sortOrder: ledger.nextSortOrder(for: kind))
        updated.name = name
        updated.icon = icon
        do {
            try model.commit { try $0.save(updated) }
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}

/// Erasing everything needs the word typed out, so it can't happen by accident.
struct EraseSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var confirmation = ""

    private let word = "ERASE"
    private var isConfirmed: Bool { confirmation.trimmingCharacters(in: .whitespaces).uppercased() == word }

    var body: some View {
        SheetFrame(
            title: "Erase everything?",
            subtitle: "This permanently deletes every transaction, person, category and setting on this Mac. It can't be undone. "
                + "Make a backup first if you might want any of it back.",
            width: 440
        ) {
            Button("Back Up First…") { model.backUp() }
                .buttonStyle(SecondaryButtonStyle())
            Field(label: "Type \(word) to confirm") {
                InsetTextField(placeholder: word, text: $confirmation)
            }
        } footer: {
            Spacer()
            Button("Cancel") { dismiss() }
                .buttonStyle(SecondaryButtonStyle())
                .keyboardShortcut(.cancelAction)
            Button("Erase Everything") {
                dismiss()
                model.eraseEverything()
            }
            .buttonStyle(DestructiveButtonStyle())
            .disabled(!isConfirmed)
        }
    }
}

struct DestructiveButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Typography.bodyEmphasis)
            .foregroundColor(.white)
            .padding(.horizontal, 14)
            .frame(minHeight: 30)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Palette.attention))
            .opacity(isEnabled ? (configuration.isPressed ? 0.85 : 1) : 0.4)
            .contentShape(Rectangle())
    }
}
