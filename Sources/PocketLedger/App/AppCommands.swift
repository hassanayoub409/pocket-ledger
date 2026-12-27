import PocketLedgerCore
import SwiftUI

/// Menu bar commands and keyboard shortcuts.
struct AppCommands: Commands {
    @ObservedObject var model: AppModel

    private var isReady: Bool { model.ledger != nil }

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Group {
                Button("Money Spent…") { model.sheet = .newEntry(.expense) }
                    .keyboardShortcut("n", modifiers: .command)
                Button("Money Received…") { model.sheet = .newEntry(.income) }
                    .keyboardShortcut("n", modifiers: [.command, .shift])
                Divider()
                Button("Lend Money…") { model.sheet = .newEntry(.lend) }
                    .keyboardShortcut("l", modifiers: .command)
                Button("Borrow Money…") { model.sheet = .newEntry(.borrow) }
                    .keyboardShortcut("b", modifiers: .command)
                Button("Record a Repayment…") { model.sheet = .repay(debtID: nil) }
                    .keyboardShortcut("r", modifiers: [.command, .shift])
                Divider()
                Button("Correct My Balance…") { model.sheet = .correctBalance }
            }
            .disabled(!isReady)
        }

        CommandGroup(replacing: .saveItem) {
            Button("Back Up…") { model.backUp() }
                .keyboardShortcut("s", modifiers: [.command, .shift])
                .disabled(!isReady)
            Button("Restore from Backup…") { model.restoreFromBackup() }
            Button("Export Transactions as CSV…") { model.exportCSV() }
                .keyboardShortcut("e", modifiers: [.command, .shift])
                .disabled(!isReady)
        }

        CommandGroup(after: .sidebar) {
            Divider()
            ForEach(Array(AppSection.allCases.enumerated()), id: \.element) { index, section in
                Button(section.title) { model.show(section) }
                    .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
                    .disabled(!isReady)
            }
        }
    }
}
