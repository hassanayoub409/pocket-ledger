import PocketLedgerCore
import SwiftUI

/// Type scale. Screen titles use New York (the system serif) for a quiet
/// notebook character; everything else, figures included, is SF Pro.
enum Typography {
    static let screenTitle = Font.system(size: 28, weight: .semibold, design: .serif)
    static let sheetTitle = Font.system(size: 20, weight: .semibold, design: .serif)
    static let cardTitle = Font.system(size: 15, weight: .semibold)
    static let hero = Font.system(size: 52, weight: .semibold)
    static let figure = Font.system(size: 22, weight: .semibold)
    static let amountInput = Font.system(size: 34, weight: .semibold)
    static let body = Font.system(size: 13)
    static let bodyEmphasis = Font.system(size: 13, weight: .medium)
    static let label = Font.system(size: 12, weight: .medium)
    static let caption = Font.system(size: 11)
}

/// How each kind of entry looks: an icon and a tint, so direction is never colour alone.
extension EntryKind {
    var symbol: String {
        switch self {
        case .expense: return "arrow.up.right"
        case .income: return "arrow.down.left"
        case .reimbursement: return "arrow.uturn.backward"
        case .lend: return "arrowshape.turn.up.right"
        case .borrow: return "arrowshape.turn.up.left"
        case .repaymentReceived: return "arrow.uturn.left.circle"
        case .repaymentMade: return "arrow.uturn.right.circle"
        case .adjustment: return "slider.horizontal.3"
        }
    }

    var tint: Color {
        switch self {
        case .expense: return Palette.moneyOut
        case .income, .reimbursement: return Palette.moneyIn
        case .lend, .repaymentReceived: return Palette.owedToYou
        case .borrow, .repaymentMade: return Palette.youOwe
        case .adjustment: return Palette.inkSecondary
        }
    }

    var softTint: Color {
        switch self {
        case .expense: return Palette.moneyOutSoft
        case .income, .reimbursement: return Palette.moneyInSoft
        case .lend, .repaymentReceived: return Palette.owedToYouSoft
        case .borrow, .repaymentMade: return Palette.youOweSoft
        case .adjustment: return Palette.surfaceSunken
        }
    }

    /// Short verb used on buttons and sheet titles.
    var actionTitle: String {
        switch self {
        case .expense: return "Money spent"
        case .income: return "Money received"
        case .reimbursement: return "Money paid back to you"
        case .lend: return "Lend money"
        case .borrow: return "Borrow money"
        case .repaymentReceived: return "Repayment received"
        case .repaymentMade: return "Repayment made"
        case .adjustment: return "Balance correction"
        }
    }
}
