import PocketLedgerCore
import PocketLedgerStore
import SwiftUI

struct SettingsScreen: View {
    let ledger: Ledger
    let display: Display
    @EnvironmentObject private var model: AppModel
    @State private var categoryKind: CategoryKind = .expense

    var body: some View {
        ScreenScroll {
            ScreenHeader(title: "Settings")
            moneyCard
            CategoriesCard(ledger: ledger, kind: $categoryKind)
            preferencesCard
            dataCard
            aboutFooter
        }
    }

    // MARK: Money

    private var moneyCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 16) {
                CardTitle(title: "Money")
                SettingRow(title: "Currency",
                           detail: ledger.hasEntries
                               ? "Locked because you've recorded money. To use another currency, back up and erase, then start again."
                               : "You can change this until you record your first entry.") {
                    if ledger.hasEntries {
                        Text("\(ledger.currency.localizedName()) (\(ledger.currency.symbol))")
                            .font(Typography.bodyEmphasis)
                            .foregroundColor(Palette.ink)
                    } else {
                        Picker("Currency", selection: currencyBinding) {
                            ForEach(CurrencyCatalog.common + CurrencyCatalog.others()) { option in
                                Text("\(option.localizedName()) (\(option.code))").tag(option)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 240)
                    }
                }
                Hairline()
                SettingRow(title: "Starting balance",
                           detail: "\(display.amount(ledger.settings.openingBalance)) on \(display.date(ledger.settings.startDate, includeYear: true))") {
                    Button("Change…") { model.sheet = .startingBalance }
                        .buttonStyle(SecondaryButtonStyle())
                }
                Hairline()
                SettingRow(title: "Balance doesn't match your real money?",
                           detail: "Record a correction instead of changing past entries.") {
                    Button("Correct Balance…") { model.sheet = .correctBalance }
                        .buttonStyle(SecondaryButtonStyle())
                }
            }
        }
    }

    private var currencyBinding: Binding<Currency> {
        Binding(
            get: { ledger.currency },
            set: { newValue in
                var settings = ledger.settings
                settings.currency = newValue
                model.perform { try $0.update(settings) }
            }
        )
    }

    // MARK: Preferences

    private var preferencesCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 16) {
                CardTitle(title: "Preferences")
                SettingRow(title: "Appearance") {
                    Picker("Appearance", selection: setting(\.appearance)) {
                        Text("Match system").tag(AppearancePreference.system)
                        Text("Light").tag(AppearancePreference.light)
                        Text("Dark").tag(AppearancePreference.dark)
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 260)
                }
                Hairline()
                SettingRow(title: "Week starts on", detail: "Used for “This week” in Insights.") {
                    Picker("Week starts on", selection: setting(\.firstWeekday)) {
                        Text("Sunday").tag(1)
                        Text("Monday").tag(2)
                        Text("Saturday").tag(7)
                    }
                    .labelsHidden()
                    .frame(width: 160)
                }
                Hairline()
                SettingRow(title: "Date format") {
                    Picker("Date format", selection: setting(\.dateStyle)) {
                        Text("Match system").tag(DateStylePreference.system)
                        Text(sample("d MMM yyyy")).tag(DateStylePreference.dayMonthYear)
                        Text(sample("MMM d, yyyy")).tag(DateStylePreference.monthDayYear)
                        Text(sample("yyyy-MM-dd")).tag(DateStylePreference.iso)
                    }
                    .labelsHidden()
                    .frame(width: 160)
                }
            }
        }
    }

    private func setting<Value>(_ keyPath: WritableKeyPath<LedgerSettings, Value>) -> Binding<Value> {
        Binding(
            get: { ledger.settings[keyPath: keyPath] },
            set: { newValue in
                var settings = ledger.settings
                settings[keyPath: keyPath] = newValue
                model.perform { try $0.update(settings) }
            }
        )
    }

    private func sample(_ format: String) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = format
        return formatter.string(from: display.today.date())
    }

    // MARK: Data

    private var dataCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 16) {
                CardTitle(title: "Your data")
                Text("Everything is stored only on this Mac. Nothing is sent anywhere.")
                    .font(Typography.body)
                    .foregroundColor(Palette.inkSecondary)
                Group {
                    SettingRow(title: "Back up", detail: "Saves a complete copy you can restore later, or on another Mac.") {
                        Button("Back Up…") { model.backUp() }
                            .buttonStyle(SecondaryButtonStyle())
                    }
                    Hairline()
                    SettingRow(title: "Restore from a backup", detail: "Replaces everything here with the backup's contents.") {
                        Button("Restore…") { model.restoreFromBackup() }
                            .buttonStyle(SecondaryButtonStyle())
                    }
                    Hairline()
                    SettingRow(title: "Export to spreadsheet", detail: "A CSV file of every transaction, for Numbers or Excel.") {
                        Button("Export CSV…") { model.exportCSV() }
                            .buttonStyle(SecondaryButtonStyle())
                    }
                    Hairline()
                    SettingRow(title: "Data folder", detail: model.dataFolderURL.path) {
                        Button("Show in Finder") { model.revealDataFolder() }
                            .buttonStyle(SecondaryButtonStyle())
                    }
                    Hairline()
                    SettingRow(title: "Erase everything", detail: "Deletes all records from this Mac and starts over.") {
                        Button("Erase…") { model.sheet = .erase }
                            .buttonStyle(.plain)
                            .font(Typography.bodyEmphasis)
                            .foregroundColor(Palette.attention)
                    }
                }
            }
        }
    }

    private var aboutFooter: some View {
        HStack(spacing: 10) {
            AppMark(size: 22)
            Text("Pocket Ledger \(Self.version)")
                .font(Typography.caption)
                .foregroundColor(Palette.inkTertiary)
        }
        .frame(maxWidth: .infinity)
    }

    private static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "development build"
    }
}

/// Title and explanation on the left, control on the right.
struct SettingRow<Control: View>: View {
    let title: String
    var detail: String?
    @ViewBuilder var control: Control

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(Typography.bodyEmphasis)
                    .foregroundColor(Palette.ink)
                if let detail = detail {
                    Text(detail)
                        .font(Typography.caption)
                        .foregroundColor(Palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
            }
            Spacer(minLength: 16)
            control
        }
    }
}

/// Add, rename, turn off and remove categories.
private struct CategoriesCard: View {
    let ledger: Ledger
    @Binding var kind: CategoryKind
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    CardTitle(title: "Categories")
                    Picker("Kind", selection: $kind) {
                        Text("Spending").tag(CategoryKind.expense)
                        Text("Income").tag(CategoryKind.income)
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 180)
                    Spacer()
                    Button("Add Category…") { model.sheet = .category(nil, kind) }
                        .buttonStyle(SecondaryButtonStyle())
                }
                Text("Turned-off categories can't be picked for new entries, but stay on older ones.")
                    .font(Typography.caption)
                    .foregroundColor(Palette.inkSecondary)

                VStack(spacing: 0) {
                    ForEach(ledger.categories(for: kind, includeInactive: true)) { category in
                        CategoryRow(category: category, isUsed: ledger.entries.contains { $0.categoryID == category.id })
                        if category.id != ledger.categories(for: kind, includeInactive: true).last?.id { Hairline() }
                    }
                }
            }
        }
    }
}

private struct CategoryRow: View {
    let category: LedgerCategory
    let isUsed: Bool
    @EnvironmentObject private var model: AppModel

    var body: some View {
        HStack(spacing: 12) {
            CategoryIcon(symbol: category.icon, tint: category.isActive ? (category.kind == .expense ? Palette.moneyOut : Palette.moneyIn) : Palette.inkTertiary)
            Text(category.name)
                .font(Typography.body)
                .foregroundColor(category.isActive ? Palette.ink : Palette.inkTertiary)
            if !category.isActive { Tag(text: "Off") }
            Spacer()
            Button("Rename…") { model.sheet = .category(category, category.kind) }
                .buttonStyle(.plain)
                .font(Typography.label)
                .foregroundColor(Palette.accent)
            Toggle("Active", isOn: Binding(
                get: { category.isActive },
                set: { isOn in
                    var updated = category
                    updated.isActive = isOn
                    model.perform { try $0.save(updated) }
                }
            ))
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.small)
            .help(category.isActive ? "Turn off" : "Turn on")
            Button {
                model.perform { try $0.deleteCategory(category.id) }
            } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.plain)
            .foregroundColor(isUsed ? Palette.inkTertiary.opacity(0.4) : Palette.inkSecondary)
            .disabled(isUsed)
            .help(isUsed ? "Used by past entries. Turn it off instead." : "Delete category")
        }
        .padding(.vertical, 8)
    }
}
