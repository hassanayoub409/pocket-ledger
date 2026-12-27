import PocketLedgerCore
import SwiftUI

/// First launch: pick a currency and say how much money you have. Nothing else.
struct SetupView: View {
    @EnvironmentObject private var model: AppModel

    @State private var currency = CurrencyCatalog.suggested()
    @State private var amountText = ""
    @State private var startDate = LocalDate.today()
    @State private var showsMoreOptions = false
    @State private var error: String?
    @FocusState private var amountFocused: Bool

    private let otherCurrencies = CurrencyCatalog.others()

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                VStack(spacing: 10) {
                    AppMark(size: 56)
                    Text("Welcome to Pocket Ledger")
                        .font(.system(size: 30, weight: .semibold, design: .serif))
                        .foregroundColor(Palette.ink)
                    Text("A simple record of the money you spend, receive, lend and borrow.\nEverything stays on this Mac. No account needed.")
                        .font(Typography.body)
                        .foregroundColor(Palette.inkSecondary)
                        .multilineTextAlignment(.center)
                }

                Card(padding: 24) {
                    VStack(alignment: .leading, spacing: 22) {
                        Field(label: "Which currency do you use?") {
                            Picker("Currency", selection: $currency) {
                                Section {
                                    ForEach(CurrencyCatalog.common) { option in
                                        Text("\(option.localizedName()) (\(option.symbol))").tag(option)
                                    }
                                }
                                Section {
                                    ForEach(otherCurrencies) { option in
                                        Text("\(option.localizedName()) (\(option.code))").tag(option)
                                    }
                                }
                            }
                            .labelsHidden()
                            .frame(maxWidth: 320)
                        }

                        Field(label: "How much money do you have right now?") {
                            AmountField(currency: currency, text: $amountText, error: error, focus: $amountFocused, onSubmit: start)
                            Text("Add up your cash, bank account and wallets like Easypaisa or JazzCash. A rough figure is fine. You can correct it later.")
                                .font(Typography.caption)
                                .foregroundColor(Palette.inkTertiary)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        DisclosureGroup(isExpanded: $showsMoreOptions) {
                            Field(label: "Start counting from") {
                                DatePicker("Start date", selection: $startDate.asDate, displayedComponents: .date)
                                    .labelsHidden()
                                    .datePickerStyle(.field)
                                    .frame(width: 130)
                            }
                            .padding(.top, 10)
                        } label: {
                            Text("More options")
                                .font(Typography.label)
                                .foregroundColor(Palette.inkSecondary)
                        }

                        HStack {
                            Text("You can change these later in Settings, except the currency once you've recorded money.")
                                .font(Typography.caption)
                                .foregroundColor(Palette.inkTertiary)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 16)
                            Button(trimmedAmount.isEmpty ? "Start at Zero" : "Start", action: start)
                                .buttonStyle(PrimaryButtonStyle())
                                .keyboardShortcut(.defaultAction)
                        }
                    }
                }
                .frame(maxWidth: 520)
            }
            .padding(40)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.canvas)
        .onAppear {
            DispatchQueue.main.async { amountFocused = true }
        }
        .onChange(of: amountText) { _ in error = nil }
    }

    private var trimmedAmount: String { amountText.trimmingCharacters(in: .whitespaces) }

    private func start() {
        var opening: Int64 = 0
        if !trimmedAmount.isEmpty {
            // Setup is the one place a zero is fine: it just means "nothing yet".
            switch AmountParser.parse(trimmedAmount, currency: currency) {
            case .success(let value): opening = value
            case .failure(.notPositive) where Double(trimmedAmount) == 0: opening = 0
            case .failure(let failure):
                error = failure.localizedDescription
                return
            }
        }
        model.completeSetup(LedgerSettings(currency: currency, openingBalance: opening, startDate: startDate))
    }
}

/// The app's mark, drawn rather than shipped as an image so it stays crisp.
struct AppMark: View {
    var size: CGFloat = 40

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                .fill(Palette.accent)
            VStack(spacing: size * 0.09) {
                ForEach(0..<3) { index in
                    Capsule()
                        .fill(Palette.onAccent.opacity(index == 0 ? 1 : 0.55))
                        .frame(width: size * (index == 0 ? 0.5 : 0.42), height: size * 0.07)
                        .frame(width: size * 0.5, alignment: .leading)
                }
            }
            .offset(x: size * 0.02)
            Rectangle()
                .fill(Palette.onAccent.opacity(0.35))
                .frame(width: size * 0.035, height: size * 0.62)
                .offset(x: -size * 0.3)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
