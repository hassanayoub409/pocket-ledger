import Foundation

/// The single currency a ledger is kept in.
public struct Currency: Hashable, Codable, Identifiable {
    /// ISO 4217 code, e.g. `PKR`.
    public let code: String
    /// What people write before the amount, e.g. `Rs`.
    public let symbol: String
    /// Digits after the decimal point in the smallest unit (2 for paisa/cents).
    public let minorDigits: Int

    public var id: String { code }

    public init(code: String, symbol: String, minorDigits: Int) {
        self.code = code
        self.symbol = symbol
        self.minorDigits = minorDigits
    }

    /// 10^minorDigits — how many minor units make one major unit.
    public var minorUnitsPerMajor: Int64 {
        var value: Int64 = 1
        for _ in 0..<minorDigits { value *= 10 }
        return value
    }

    public func localizedName(locale: Locale = .current) -> String {
        locale.localizedString(forCurrencyCode: code) ?? code
    }
}

public enum CurrencyCatalog {
    /// Everyday symbols that read better than ISO codes or locale-dependent output.
    private static let preferredSymbols: [String: String] = [
        "PKR": "Rs", "INR": "₹", "LKR": "Rs", "NPR": "Rs", "BDT": "৳",
        "USD": "$", "CAD": "CA$", "AUD": "A$", "NZD": "NZ$", "SGD": "S$", "HKD": "HK$",
        "EUR": "€", "GBP": "£", "JPY": "¥", "CNY": "¥", "KRW": "₩", "TRY": "₺",
        "AED": "AED", "SAR": "SAR", "QAR": "QAR", "KWD": "KWD", "OMR": "OMR", "BHD": "BHD",
        "MYR": "RM", "IDR": "Rp", "PHP": "₱", "THB": "฿", "VND": "₫", "NGN": "₦",
        "ZAR": "R", "EGP": "E£", "CHF": "CHF", "SEK": "kr", "NOK": "kr", "DKK": "kr",
        "BRL": "R$", "MXN": "MX$", "RUB": "₽", "UAH": "₴", "PLN": "zł"
    ]

    /// Shown at the top of the currency picker.
    public static let commonCodes = [
        "PKR", "USD", "EUR", "GBP", "INR", "AED", "SAR", "BDT", "CAD", "AUD", "TRY", "MYR"
    ]

    public static func currency(code: String) -> Currency {
        let upper = code.uppercased()
        return Currency(code: upper, symbol: symbol(for: upper), minorDigits: minorDigits(for: upper))
    }

    public static var common: [Currency] { commonCodes.map(currency(code:)) }

    /// Every ISO currency the system knows, excluding the common ones, sorted by name.
    public static func others(locale: Locale = .current) -> [Currency] {
        let common = Set(commonCodes)
        return Locale.isoCurrencyCodes
            .filter { !common.contains($0) && locale.localizedString(forCurrencyCode: $0) != nil }
            .map(currency(code:))
            .sorted { $0.localizedName(locale: locale) < $1.localizedName(locale: locale) }
    }

    /// A sensible first suggestion based on the Mac's region.
    public static func suggested(locale: Locale = .current) -> Currency {
        currency(code: locale.currencyCode ?? "PKR")
    }

    private static func symbol(for code: String) -> String {
        if let preferred = preferredSymbols[code] { return preferred }
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = code
        let symbol = formatter.currencySymbol ?? code
        return symbol.isEmpty ? code : symbol
    }

    // ISO 4217 minor units. Locale formatters sometimes report display rounding
    // instead (e.g. 0 for PKR), which must not decide how amounts are stored.
    private static let zeroDecimal: Set<String> = [
        "BIF", "CLP", "DJF", "GNF", "ISK", "JPY", "KMF", "KRW", "PYG", "RWF",
        "UGX", "UYI", "VND", "VUV", "XAF", "XOF", "XPF"
    ]
    private static let threeDecimal: Set<String> = ["BHD", "IQD", "JOD", "KWD", "LYD", "OMR", "TND"]

    private static func minorDigits(for code: String) -> Int {
        if zeroDecimal.contains(code) { return 0 }
        if threeDecimal.contains(code) { return 3 }
        return 2
    }
}
