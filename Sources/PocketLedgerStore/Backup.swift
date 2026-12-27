import Foundation
import PocketLedgerCore

/// A complete, human-readable copy of the ledger (JSON).
public struct Backup: Codable {
    public static let formatIdentifier = "pocket-ledger-backup"
    public static let currentVersion = 1
    public static let fileExtension = "pocketledger"

    public var format: String
    public var version: Int
    public var exportedAt: Date
    public var settings: LedgerSettings
    public var categories: [LedgerCategory]
    public var people: [Person]
    public var entries: [Entry]

    public init(ledger: Ledger, exportedAt: Date = Date()) {
        format = Self.formatIdentifier
        version = Self.currentVersion
        self.exportedAt = exportedAt
        settings = ledger.settings
        categories = ledger.categories.sorted { ($0.kind.rawValue, $0.sortOrder) < ($1.kind.rawValue, $1.sortOrder) }
        people = ledger.people.sorted { $0.createdAt < $1.createdAt }
        entries = ledger.entries.sorted { ($0.date, $0.createdAt) < ($1.date, $1.createdAt) }
    }

    public var ledger: Ledger {
        Ledger(settings: settings, entries: entries, people: people, categories: categories)
    }

    public enum BackupError: Error, LocalizedError, Equatable {
        case notABackup
        case newerVersion
        case damaged(String)

        public var errorDescription: String? {
            switch self {
            case .notABackup: return "This file isn't a Pocket Ledger backup."
            case .newerVersion: return "This backup was made by a newer version of Pocket Ledger."
            case .damaged(let detail): return "This backup is damaged and can't be restored (\(detail))."
            }
        }
    }

    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        // Seconds as a number round-trip exactly; ISO 8601 strings would drop sub-second precision.
        encoder.dateEncodingStrategy = .secondsSince1970
        return try encoder.encode(self)
    }

    /// Reads a backup and checks that its records refer to each other correctly.
    public static func decode(_ data: Data) throws -> Backup {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970

        struct Header: Decodable { let format: String?; let version: Int? }
        guard let header = try? decoder.decode(Header.self, from: data), header.format == formatIdentifier else {
            throw BackupError.notABackup
        }
        if (header.version ?? 0) > currentVersion { throw BackupError.newerVersion }

        let backup: Backup
        do {
            backup = try decoder.decode(Backup.self, from: data)
        } catch {
            throw BackupError.damaged("unreadable records")
        }
        try backup.checkIntegrity()
        return backup
    }

    func checkIntegrity() throws {
        func unique<T: Hashable>(_ ids: [T], _ what: String) throws {
            if Set(ids).count != ids.count { throw BackupError.damaged("duplicate \(what)") }
        }
        try unique(entries.map(\.id), "entries")
        try unique(people.map(\.id), "people")
        try unique(categories.map(\.id), "categories")

        let entryByID = Dictionary(uniqueKeysWithValues: entries.map { ($0.id, $0) })
        let personIDs = Set(people.map(\.id))
        let categoryIDs = Set(categories.map(\.id))

        for entry in entries {
            if entry.kind != .adjustment && entry.amount <= 0 { throw BackupError.damaged("non-positive amount") }
            if let id = entry.categoryID, !categoryIDs.contains(id) { throw BackupError.damaged("missing category") }
            if let id = entry.personID, !personIDs.contains(id) { throw BackupError.damaged("missing person") }
            if entry.kind.involvesPerson && entry.personID == nil { throw BackupError.damaged("loan without person") }
            if entry.kind.isRepayment {
                guard let debt = entry.debtID.flatMap({ entryByID[$0] }), debt.kind.debtDirection?.repaymentKind == entry.kind else {
                    throw BackupError.damaged("repayment without matching loan")
                }
            }
        }
    }
}

extension LedgerStore {
    public func makeBackup(at date: Date = Date()) throws -> Data {
        guard let ledger = try load() else { throw StoreError.notSetUp }
        return try Backup(ledger: ledger, exportedAt: date).encoded()
    }

    /// Replaces all current data with the backup's. Nothing changes if the backup is invalid.
    @discardableResult
    public func restore(from data: Data) throws -> Ledger {
        let backup = try Backup.decode(data)
        try replaceAll(with: backup.ledger)
        guard let ledger = try load() else { throw StoreError.notSetUp }
        return ledger
    }
}
