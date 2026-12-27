// swift-tools-version:5.7
import PackageDescription

let package = Package(
    name: "PocketLedger",
    platforms: [
        .macOS(.v12)
    ],
    products: [
        .executable(name: "PocketLedger", targets: ["PocketLedger"]),
        .library(name: "PocketLedgerCore", targets: ["PocketLedgerCore"]),
        .library(name: "PocketLedgerStore", targets: ["PocketLedgerStore"])
    ],
    targets: [
        // Pure domain: money, entries, balance rules, validation, reporting.
        // No UI and no persistence, so every rule is unit-testable.
        .target(
            name: "PocketLedgerCore",
            path: "Sources/PocketLedgerCore"
        ),

        // Local persistence on top of the system SQLite library,
        // plus backup/restore and CSV export.
        .target(
            name: "PocketLedgerStore",
            dependencies: ["PocketLedgerCore"],
            path: "Sources/PocketLedgerStore",
            linkerSettings: [.linkedLibrary("sqlite3")]
        ),

        // The SwiftUI macOS application.
        .executableTarget(
            name: "PocketLedger",
            dependencies: ["PocketLedgerCore", "PocketLedgerStore"],
            path: "Sources/PocketLedger"
        ),

        .testTarget(
            name: "PocketLedgerCoreTests",
            dependencies: ["PocketLedgerCore"],
            path: "Tests/PocketLedgerCoreTests"
        ),
        .testTarget(
            name: "PocketLedgerStoreTests",
            dependencies: ["PocketLedgerCore", "PocketLedgerStore"],
            path: "Tests/PocketLedgerStoreTests"
        )
    ]
)
