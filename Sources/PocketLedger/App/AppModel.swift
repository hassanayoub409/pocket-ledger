import AppKit
import PocketLedgerCore
import PocketLedgerStore
import SwiftUI
import UniformTypeIdentifiers

enum AppSection: String, CaseIterable, Identifiable {
    case overview, transactions, people, insights, settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: return "Overview"
        case .transactions: return "Transactions"
        case .people: return "People"
        case .insights: return "Insights"
        case .settings: return "Settings"
        }
    }

    var symbol: String {
        switch self {
        case .overview: return "house"
        case .transactions: return "list.bullet.rectangle"
        case .people: return "person.2"
        case .insights: return "chart.bar.xaxis"
        case .settings: return "gearshape"
        }
    }
}

/// The sheets the app can show. Only one is visible at a time.
enum SheetRoute: Identifiable, Equatable {
    /// `person` pre-fills the name when lending or borrowing from a person's page.
    case newEntry(EntryKind, person: String? = nil)
    case editEntry(UUID)
    case repay(debtID: UUID?)
    case editRepayment(UUID)
    case correctBalance
    case editPerson(UUID)
    case category(LedgerCategory?, CategoryKind)
    case startingBalance
    case erase

    var id: String {
        switch self {
        case .newEntry(let kind, let person): return "new-\(kind.rawValue)-\(person ?? "")"
        case .editEntry(let id): return "edit-\(id)"
        case .repay(let id): return "repay-\(id?.uuidString ?? "any")"
        case .editRepayment(let id): return "edit-repayment-\(id)"
        case .correctBalance: return "correct"
        case .editPerson(let id): return "person-\(id)"
        case .category(let category, let kind): return "category-\(category?.id.uuidString ?? kind.rawValue)"
        case .startingBalance: return "starting-balance"
        case .erase: return "erase"
        }
    }
}

/// A question that needs a yes/no before something irreversible happens.
struct Confirmation: Identifiable {
    struct Choice {
        let title: String
        let isDestructive: Bool
        let action: () -> Void
    }

    let id = UUID()
    let title: String
    let message: String
    let choices: [Choice]
}

/// Owns the store and the current ledger snapshot. Every change goes through here.
@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var ledger: Ledger?
    @Published private(set) var startupError: String?
    @Published private(set) var today = LocalDate.today()
    @Published var section: AppSection = .overview
    @Published var sheet: SheetRoute?
    @Published var confirmation: Confirmation?
    @Published var notice: String?
    /// Person to show when the People screen opens.
    @Published var focusedPersonID: UUID?
    /// Person to filter by when the Transactions screen opens.
    @Published var transactionsPersonID: UUID?

    private let store: LedgerStore?
    private var observers: [NSObjectProtocol] = []

    init() {
        var opened: LedgerStore?
        do {
            opened = try LedgerStore(url: LedgerStore.defaultURL())
            ledger = try opened?.load()
        } catch {
            opened = nil
            startupError = error.localizedDescription
        }
        store = opened
        #if DEBUG
        openDebugScreen()
        #endif
        applyAppearance()
        watchForDayChanges()
    }

    var dataFolderURL: URL { LedgerStore.defaultURL().deletingLastPathComponent() }

    var display: Display? {
        ledger.map { Display(settings: $0.settings, today: today) }
    }

    // MARK: Setup

    func completeSetup(_ settings: LedgerSettings) {
        guard let store = store else { return }
        do {
            ledger = try store.setUp(settings)
            section = .overview
            applyAppearance()
        } catch {
            present(error)
        }
    }

    // MARK: Changes

    /// Builds a change from the current ledger, saves it, and reloads.
    /// Rule violations are thrown back so forms can show them inline.
    func commit(_ build: (Ledger) throws -> ChangeSet) throws {
        guard let store = store, let ledger = ledger else { return }
        let changes = try build(ledger)
        try store.apply(changes)
        self.ledger = try store.load()
        if changes.settings != nil { applyAppearance() }
    }

    /// Like `commit`, but reports any problem in an alert. For one-click actions.
    func perform(_ build: (Ledger) throws -> ChangeSet) {
        do { try commit(build) } catch { present(error) }
    }

    func present(_ error: Error) {
        confirmation = Confirmation(
            title: "That didn't work",
            message: error.localizedDescription,
            choices: [.init(title: "OK", isDestructive: false, action: {})]
        )
    }

    func show(_ section: AppSection) {
        self.section = section
    }

    func showPerson(_ id: UUID?) {
        focusedPersonID = id
        section = .people
    }

    func showTransactions(for personID: UUID) {
        transactionsPersonID = personID
        section = .transactions
    }

    // MARK: Crossing out and deleting

    func crossOut(_ id: UUID) {
        perform { try $0.void(id) }
    }

    func bringBack(_ id: UUID) {
        perform { try $0.restore(id) }
    }

    /// Asks before deleting. Loans with repayments get the gentler "cross out" offered first.
    func requestDelete(_ id: UUID) {
        guard let ledger = ledger, let entry = ledger.entry(id) else { return }
        let title = ledger.title(for: entry)
        let repaymentCount = entry.kind.opensDebt ? ledger.repayments(of: id, includeVoid: true).count : 0

        if repaymentCount > 0 {
            let noun = repaymentCount == 1 ? "1 repayment" : "\(repaymentCount) repayments"
            confirmation = Confirmation(
                title: "Delete “\(title)” and its \(noun)?",
                message: "Deleting removes the record and every repayment for good. "
                    + "Crossing it out instead keeps it in your history without counting it, and you can bring it back later.",
                choices: [
                    .init(title: "Cross Out Instead", isDestructive: false) { [weak self] in self?.crossOut(id) },
                    .init(title: "Delete Everything", isDestructive: true) { [weak self] in self?.perform { try $0.delete(id) } },
                    .init(title: "Keep", isDestructive: false, action: {})
                ]
            )
        } else {
            confirmation = Confirmation(
                title: "Delete “\(title)”?",
                message: "This removes it for good. To keep it in your history without counting it, cross it out instead.",
                choices: [
                    .init(title: "Delete", isDestructive: true) { [weak self] in self?.perform { try $0.delete(id) } },
                    .init(title: "Keep", isDestructive: false, action: {})
                ]
            )
        }
    }

    // MARK: Backup, export, erase

    func backUp() {
        guard let store = store, let display = display else { return }
        let panel = NSSavePanel()
        panel.title = "Back Up Pocket Ledger"
        panel.nameFieldStringValue = "Pocket Ledger Backup \(display.today.isoString).\(Backup.fileExtension)"
        panel.allowedContentTypes = [UTType(filenameExtension: Backup.fileExtension) ?? .json]
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try store.makeBackup().write(to: url, options: .atomic)
            notice = "Backup saved to \(url.lastPathComponent)."
        } catch {
            present(error)
        }
    }

    func exportCSV() {
        guard let ledger = ledger, let display = display else { return }
        let panel = NSSavePanel()
        panel.title = "Export Transactions"
        panel.nameFieldStringValue = "Pocket Ledger \(display.today.isoString).csv"
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try Data(CSVExporter.csv(for: ledger).utf8).write(to: url, options: .atomic)
            notice = "Exported \(ledger.entries.count) entries to \(url.lastPathComponent)."
        } catch {
            present(error)
        }
    }

    func restoreFromBackup() {
        let panel = NSOpenPanel()
        panel.title = "Restore from Backup"
        panel.allowedContentTypes = [UTType(filenameExtension: Backup.fileExtension) ?? .json, .json]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }

        let backup: Backup
        do {
            backup = try Backup.decode(Data(contentsOf: url))
        } catch {
            present(error)
            return
        }

        let exported = DateFormatter.localizedString(from: backup.exportedAt, dateStyle: .medium, timeStyle: .short)
        let replacing = ledger == nil ? "" : " Everything currently in Pocket Ledger will be replaced."
        confirmation = Confirmation(
            title: "Restore this backup?",
            message: "It was made on \(exported) and has \(backup.entries.count) entries.\(replacing) This can't be undone, "
                + "so back up your current data first if you might need it.",
            choices: [
                .init(title: "Restore", isDestructive: true) { [weak self] in self?.restore(backup) },
                .init(title: "Cancel", isDestructive: false, action: {})
            ]
        )
    }

    private func restore(_ backup: Backup) {
        guard let store = store else { return }
        do {
            try store.replaceAll(with: backup.ledger)
            ledger = try store.load()
            applyAppearance()
            notice = "Backup restored."
        } catch {
            present(error)
        }
    }

    func eraseEverything() {
        guard let store = store else { return }
        do {
            try store.eraseAll()
            ledger = nil
            section = .overview
            sheet = nil
            applyAppearance()
        } catch {
            present(error)
        }
    }

    func revealDataFolder() {
        NSWorkspace.shared.activateFileViewerSelecting([LedgerStore.defaultURL()])
    }

    // MARK: Environment

    #if DEBUG
    /// Development aid: `POCKET_LEDGER_SCREEN=insights` opens a screen directly, and
    /// `POCKET_LEDGER_SCREEN=sheet-expense` opens a sheet. Used to capture screenshots.
    private func openDebugScreen() {
        guard let value = ProcessInfo.processInfo.environment["POCKET_LEDGER_SCREEN"] else { return }
        if let section = AppSection(rawValue: value) {
            self.section = section
        } else if value.hasPrefix("sheet-"), let kind = EntryKind(rawValue: String(value.dropFirst(6))) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.sheet = .newEntry(kind) }
        }
    }
    #endif

    /// Applies the Light/Dark/System preference. Also called once the window
    /// appears, because AppKit ignores appearance changes made before launch finishes.
    func applyAppearance() {
        switch ledger?.settings.appearance ?? .system {
        case .system: NSApp?.appearance = nil
        case .light: NSApp?.appearance = NSAppearance(named: .aqua)
        case .dark: NSApp?.appearance = NSAppearance(named: .darkAqua)
        }
    }

    /// Keeps "today" correct when the Mac wakes on a new day or the app stays open past midnight.
    private func watchForDayChanges() {
        let refresh: (Notification) -> Void = { [weak self] _ in
            Task { @MainActor in
                let now = LocalDate.today()
                if self?.today != now { self?.today = now }
            }
        }
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main, using: refresh))
        observers.append(center.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main, using: refresh))
    }
}
