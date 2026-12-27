import PocketLedgerCore
import SwiftUI

/// A labelled group in a form.
struct Field<Content: View>: View {
    let label: String
    var hint: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(label)
                    .font(Typography.label)
                    .foregroundColor(Palette.inkSecondary)
                if let hint = hint {
                    Text(hint)
                        .font(Typography.caption)
                        .foregroundColor(Palette.inkTertiary)
                }
            }
            content
        }
    }
}

/// Text field drawn on the sunken paper colour.
struct InsetTextField: View {
    let placeholder: String
    @Binding var text: String
    var onSubmit: () -> Void = {}

    var body: some View {
        TextField(placeholder, text: $text)
            .textFieldStyle(.plain)
            .font(Typography.body)
            .foregroundColor(Palette.ink)
            .padding(.horizontal, 10)
            .frame(height: 30)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Palette.surfaceSunken))
            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Palette.hairline))
            .onSubmit(onSubmit)
    }
}

/// The large amount entry at the top of every money form.
struct AmountField: View {
    let currency: Currency
    @Binding var text: String
    var error: String?
    var focus: FocusState<Bool>.Binding
    var onSubmit: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(currency.symbol)
                    .font(.system(size: 22, weight: .medium))
                    .foregroundColor(Palette.inkTertiary)
                TextField("0", text: $text)
                    .textFieldStyle(.plain)
                    .font(Typography.amountInput)
                    .foregroundColor(Palette.ink)
                    .focused(focus)
                    .onSubmit(onSubmit)
                    .accessibilityLabel("Amount in \(currency.localizedName())")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Palette.surfaceSunken))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(error == nil ? Palette.hairline : Palette.attention, lineWidth: error == nil ? 1 : 1.5)
            )
            if let error = error {
                Label(error, systemImage: "exclamationmark.circle")
                    .font(Typography.label)
                    .foregroundColor(Palette.attention)
            }
        }
    }
}

/// Date picking with one-click "Today" and "Yesterday".
struct DayChooser: View {
    @Binding var day: LocalDate
    let today: LocalDate
    var range: ClosedRange<Date>?

    var body: some View {
        HStack(spacing: 6) {
            chip("Today", today)
            chip("Yesterday", today.adding(days: -1))
            Group {
                if let range = range {
                    DatePicker("Date", selection: $day.asDate, in: range, displayedComponents: .date)
                } else {
                    DatePicker("Date", selection: $day.asDate, displayedComponents: .date)
                }
            }
            .labelsHidden()
            .datePickerStyle(.field)
            .frame(width: 118)
        }
    }

    private func chip(_ title: String, _ value: LocalDate) -> some View {
        let isSelected = day == value
        return Button(title) { day = value }
            .buttonStyle(ChipButtonStyle(isSelected: isSelected))
    }
}

/// Toggle-like pill used for quick choices.
struct ChipButtonStyle: ButtonStyle {
    let isSelected: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Typography.label)
            .foregroundColor(isSelected ? Palette.onAccent : Palette.ink)
            .padding(.horizontal, 10)
            .frame(height: 26)
            .background(Capsule().fill(isSelected ? Palette.accent : Palette.surfaceSunken))
            .overlay(Capsule().strokeBorder(isSelected ? Color.clear : Palette.hairline))
            .opacity(configuration.isPressed ? 0.8 : 1)
            .contentShape(Capsule())
    }
}

/// Category choice as a grid of tappable tiles, faster than a menu.
struct CategoryGrid: View {
    let categories: [LedgerCategory]
    @Binding var selection: UUID?
    var tint: Color

    private let columns = [GridItem(.adaptive(minimum: 124), spacing: 8)]

    var body: some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
            ForEach(categories) { category in
                let isSelected = selection == category.id
                Button {
                    selection = isSelected ? nil : category.id
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: category.icon)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(isSelected ? Palette.onAccent : tint)
                            .frame(width: 14)
                        Text(category.name)
                            .font(Typography.label)
                            .foregroundColor(isSelected ? Palette.onAccent : Palette.ink)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 9)
                    .frame(height: 30)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(isSelected ? Palette.accent : Palette.surfaceSunken)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(isSelected ? Color.clear : Palette.hairline)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(category.name)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }
}

/// Name entry that suggests people already in the ledger.
struct PersonNameField: View {
    @Binding var name: String
    let people: [Person]
    var onSubmit: () -> Void = {}

    private var suggestions: [Person] {
        let query = name.trimmingCharacters(in: .whitespaces).lowercased()
        let active = people.filter { !$0.isArchived }
        let matches = query.isEmpty ? active : active.filter { $0.name.lowercased().contains(query) }
        // Hide the row once the typed name already matches exactly.
        if matches.count == 1, matches[0].name.lowercased() == query { return [] }
        return Array(matches.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }.prefix(6))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            InsetTextField(placeholder: "Name, e.g. Ali", text: $name, onSubmit: onSubmit)
            if !suggestions.isEmpty {
                HStack(spacing: 6) {
                    ForEach(suggestions) { person in
                        Button(person.name) { name = person.name }
                            .buttonStyle(ChipButtonStyle(isSelected: false))
                    }
                }
            }
        }
    }
}
