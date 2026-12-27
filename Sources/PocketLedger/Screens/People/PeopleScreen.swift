import PocketLedgerCore
import SwiftUI

/// Who owes you and whom you owe, with each person's records alongside.
struct PeopleScreen: View {
    let ledger: Ledger
    let display: Display
    @EnvironmentObject private var model: AppModel
    @State private var selectedID: UUID?

    var body: some View {
        let summaries = ledger.personSummaries(today: display.today)

        if summaries.isEmpty {
            ScreenScroll {
                ScreenHeader(title: "People")
                Card {
                    EmptyState(
                        symbol: "person.2",
                        title: "No lending or borrowing yet",
                        message: "When you lend money to someone or borrow from them, they'll appear here with what's still owed."
                    ) {
                        HStack {
                            Button("Lend Money") { model.sheet = .newEntry(.lend) }
                                .buttonStyle(PrimaryButtonStyle())
                            Button("Borrow Money") { model.sheet = .newEntry(.borrow) }
                                .buttonStyle(SecondaryButtonStyle())
                        }
                    }
                }
            }
        } else {
            HStack(spacing: 0) {
                PeopleList(summaries: summaries, display: display, selectedID: currentSelection(in: summaries))
                    .frame(width: 290)
                Rectangle().fill(Palette.hairline).frame(width: 1)
                if let id = currentSelection(in: summaries).wrappedValue, let summary = summaries.first(where: { $0.id == id }) {
                    PersonDetail(summary: summary, ledger: ledger, display: display)
                } else {
                    Color.clear
                }
            }
            .background(Palette.canvas)
            .onAppear(perform: adoptFocusedPerson)
            .onChange(of: model.focusedPersonID) { _ in adoptFocusedPerson() }
        }
    }

    /// Falls back to the first person so the detail pane is never blank.
    private func currentSelection(in summaries: [PersonSummary]) -> Binding<UUID?> {
        Binding(
            get: {
                if let id = selectedID, summaries.contains(where: { $0.id == id }) { return id }
                return summaries.first?.id
            },
            set: { selectedID = $0 }
        )
    }

    private func adoptFocusedPerson() {
        if let id = model.focusedPersonID {
            selectedID = id
            model.focusedPersonID = nil
        }
    }
}

private struct PeopleList: View {
    let summaries: [PersonSummary]
    let display: Display
    @Binding var selectedID: UUID?

    var body: some View {
        let owesYou = summaries.filter { $0.owesYou > 0 }
        let youOwe = summaries.filter { $0.youOwe > 0 }
        let settled = summaries.filter(\.isSettledUp)

        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("People")
                    .font(Typography.screenTitle)
                    .foregroundColor(Palette.ink)
                    .padding(.horizontal, 8)

                section("Owe you", total: owesYou.reduce(0) { $0 + $1.owesYou }, people: owesYou) { $0.owesYou }
                section("You owe", total: youOwe.reduce(0) { $0 + $1.youOwe }, people: youOwe) { $0.youOwe }
                section("Settled up", total: nil, people: settled) { _ in 0 }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 24)
        }
    }

    @ViewBuilder
    private func section(_ title: String, total: Int64?, people: [PersonSummary], amount: @escaping (PersonSummary) -> Int64) -> some View {
        if !people.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(title)
                    Spacer()
                    if let total = total { Text(display.amount(total)).monospacedDigit() }
                }
                .font(Typography.label)
                .foregroundColor(Palette.inkSecondary)
                .padding(.horizontal, 8)
                .padding(.bottom, 2)

                ForEach(people) { summary in
                    PersonRow(summary: summary, amount: amount(summary), display: display, isSelected: selectedID == summary.id) {
                        selectedID = summary.id
                    }
                }
            }
        }
    }
}

private struct PersonRow: View {
    let summary: PersonSummary
    let amount: Int64
    let display: Display
    let isSelected: Bool
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Initials(name: summary.person.name, size: 28)
                VStack(alignment: .leading, spacing: 1) {
                    Text(summary.person.name)
                        .font(Typography.bodyEmphasis)
                        .foregroundColor(Palette.ink)
                        .lineLimit(1)
                    if summary.hasOverdue {
                        Label("Overdue", systemImage: "exclamationmark.circle.fill")
                            .font(Typography.caption)
                            .foregroundColor(Palette.attention)
                    }
                }
                Spacer(minLength: 8)
                if amount > 0 {
                    Text(display.amount(amount))
                        .font(Typography.bodyEmphasis)
                        .monospacedDigit()
                        .foregroundColor(Palette.ink)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isSelected ? Palette.accentSoft : (isHovering ? Palette.surfaceHover : Color.clear))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// A round monogram, so people are recognisable at a glance without photos.
struct Initials: View {
    let name: String
    var size: CGFloat = 32

    private var letters: String {
        let words = name.split(separator: " ").prefix(2)
        return words.compactMap(\.first).map { String($0).uppercased() }.joined()
    }

    var body: some View {
        Text(letters.isEmpty ? "?" : letters)
            .font(.system(size: size * 0.38, weight: .semibold, design: .serif))
            .foregroundColor(Palette.accent)
            .frame(width: size, height: size)
            .background(Circle().fill(Palette.accentSoft))
            .accessibilityHidden(true)
    }
}
