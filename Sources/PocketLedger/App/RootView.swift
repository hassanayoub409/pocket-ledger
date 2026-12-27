import PocketLedgerCore
import SwiftUI

struct RootView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Group {
            if let error = model.startupError {
                StartupErrorView(message: error)
            } else if let ledger = model.ledger, let display = model.display {
                MainWindow(ledger: ledger, display: display)
            } else {
                SetupView()
            }
        }
        .onAppear { model.applyAppearance() }
        .alert(
            model.confirmation?.title ?? "",
            isPresented: Binding(get: { model.confirmation != nil }, set: { if !$0 { model.confirmation = nil } }),
            presenting: model.confirmation
        ) { confirmation in
            ForEach(confirmation.choices.indices, id: \.self) { index in
                let choice = confirmation.choices[index]
                Button(choice.title, role: choice.isDestructive ? .destructive : nil, action: choice.action)
            }
        } message: { confirmation in
            Text(confirmation.message)
        }
    }
}

private struct MainWindow: View {
    let ledger: Ledger
    let display: Display
    @EnvironmentObject private var model: AppModel

    var body: some View {
        NavigationView {
            Sidebar(ledger: ledger, display: display)
                .frame(minWidth: 200, idealWidth: 220, maxWidth: 280)
            detail
                .frame(minWidth: 640, maxWidth: .infinity, maxHeight: .infinity)
                .background(Palette.canvas)
        }
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Button {
                    NSApp.keyWindow?.firstResponder?.tryToPerform(#selector(NSSplitViewController.toggleSidebar(_:)), with: nil)
                } label: {
                    Label("Toggle Sidebar", systemImage: "sidebar.left")
                }
                .help("Show or hide the sidebar")
            }
            ToolbarItem(placement: .primaryAction) {
                RecordMenu()
            }
        }
        .sheet(item: $model.sheet) { route in
            SheetHost(route: route)
                .environmentObject(model)
        }
        .overlay(alignment: .bottom) { NoticeBanner() }
        .accentColor(Palette.accent)
    }

    @ViewBuilder private var detail: some View {
        switch model.section {
        case .overview: OverviewScreen(ledger: ledger, display: display)
        case .transactions: TransactionsScreen(ledger: ledger, display: display)
        case .people: PeopleScreen(ledger: ledger, display: display)
        case .insights: InsightsScreen(ledger: ledger, display: display)
        case .settings: SettingsScreen(ledger: ledger, display: display)
        }
    }
}

/// The toolbar's "+" button. A click records spending; the menu has everything else.
private struct RecordMenu: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Menu {
            Button("Money Spent…") { model.sheet = .newEntry(.expense) }
            Button("Money Received…") { model.sheet = .newEntry(.income) }
            Divider()
            Button("Lend Money…") { model.sheet = .newEntry(.lend) }
            Button("Borrow Money…") { model.sheet = .newEntry(.borrow) }
            Button("Record a Repayment…") { model.sheet = .repay(debtID: nil) }
            Divider()
            Button("Correct My Balance…") { model.sheet = .correctBalance }
        } label: {
            Label("Record", systemImage: "plus")
        } primaryAction: {
            model.sheet = .newEntry(.expense)
        }
        .help("Record money spent (click) or something else (hold)")
    }
}

/// Picks the right sheet for a route.
private struct SheetHost: View {
    let route: SheetRoute
    @EnvironmentObject private var model: AppModel

    var body: some View {
        if let ledger = model.ledger, let display = model.display {
            switch route {
            case .newEntry(let kind, let person):
                EntrySheet(ledger: ledger, display: display, editing: nil, initialKind: kind, personName: person ?? "")
            case .editEntry(let id):
                EntrySheet(ledger: ledger, display: display, editing: ledger.entry(id), initialKind: ledger.entry(id)?.kind ?? .expense,
                           personName: ledger.person(ledger.entry(id)?.personID)?.name ?? "")
            case .repay(let debtID):
                RepaymentSheet(ledger: ledger, display: display, debtID: debtID, editing: nil)
            case .editRepayment(let id):
                RepaymentSheet(ledger: ledger, display: display, debtID: ledger.entry(id)?.debtID, editing: ledger.entry(id))
            case .correctBalance:
                CorrectBalanceSheet(ledger: ledger, display: display)
            case .editPerson(let id):
                PersonSheet(ledger: ledger, person: ledger.person(id))
            case .category(let category, let kind):
                CategorySheet(ledger: ledger, category: category, kind: kind)
            case .startingBalance:
                StartingBalanceSheet(ledger: ledger, display: display)
            case .erase:
                EraseSheet()
            }
        }
    }
}

/// A brief confirmation that slides up from the bottom, e.g. after a backup.
private struct NoticeBanner: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        if let notice = model.notice {
            Label(notice, systemImage: "checkmark.circle")
                .font(Typography.bodyEmphasis)
                .foregroundColor(Palette.onAccent)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Capsule().fill(Palette.accent))
                .padding(.bottom, 24)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .task(id: notice) {
                    try? await Task.sleep(nanoseconds: 3_500_000_000)
                    withAnimation { model.notice = nil }
                }
        }
    }
}

private struct StartupErrorView: View {
    let message: String
    @EnvironmentObject private var model: AppModel

    var body: some View {
        EmptyState(
            symbol: "exclamationmark.triangle",
            title: "Pocket Ledger couldn't open your data",
            message: "\(message)\n\nYour data folder hasn't been changed. Quit and try again, or restore a backup."
        ) {
            HStack {
                Button("Show Data Folder") { model.revealDataFolder() }
                    .buttonStyle(SecondaryButtonStyle())
                Button("Quit") { NSApp.terminate(nil) }
                    .buttonStyle(PrimaryButtonStyle())
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Palette.canvas)
    }
}
