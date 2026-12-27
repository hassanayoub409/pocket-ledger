import PocketLedgerCore
import SwiftUI

struct Sidebar: View {
    let ledger: Ledger
    let display: Display
    @EnvironmentObject private var model: AppModel

    private var selection: Binding<AppSection?> {
        Binding(get: { model.section }, set: { if let section = $0 { model.section = section } })
    }

    private var attentionCount: Int {
        ledger.dueSoon(within: 0, today: display.today).count
    }

    var body: some View {
        List(selection: selection) {
            Section {
                ForEach(AppSection.allCases) { section in
                    Label {
                        Text(section.title)
                    } icon: {
                        Image(systemName: section.symbol).foregroundColor(Palette.accent)
                    }
                    .tag(section)
                    .badge(section == .people ? attentionCount : 0)
                }
            } header: {
                Text("Pocket Ledger")
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) {
            BalanceFooter(balance: ledger.balance(), display: display)
        }
    }
}

/// Keeps the one number that matters visible from every screen.
private struct BalanceFooter: View {
    let balance: Int64
    let display: Display

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Money you have")
                .font(Typography.caption)
                .foregroundColor(Palette.inkSecondary)
            Text(display.amount(balance))
                .font(.system(size: 15, weight: .semibold))
                .monospacedDigit()
                .foregroundColor(balance < 0 ? Palette.attention : Palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .overlay(alignment: .top) { Hairline() }
        .accessibilityElement(children: .combine)
    }
}
