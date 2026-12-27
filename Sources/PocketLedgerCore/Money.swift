import Foundation

/// Formats integer minor-unit amounts for display.
///
/// Amounts are never stored as floating point. Formatting works on the integer
/// directly, so `45050` paisa is always shown as `Rs 450.50`.
public struct MoneyFormatter {
    public enum SignStyle {
        /// `Rs 450`, `−Rs 450`
        case automatic
        /// `+Rs 450`, `−Rs 450`
        case always
        /// `Rs 450` for both signs; the caller conveys direction another way.
        case never
    }

    public let currency: Currency
    private let groupingSeparator: String
    private let decimalSeparator: String

    public init(currency: Currency, locale: Locale = .current) {
        self.currency = currency
        self.groupingSeparator = locale.groupingSeparator ?? ","
        self.decimalSeparator = locale.decimalSeparator ?? "."
    }

    /// The typographic minus sign, which lines up with digits better than a hyphen.
    public static let minus = "\u{2212}"

    public func string(_ minor: Int64, sign: SignStyle = .automatic, alwaysShowFraction: Bool = false) -> String {
        let magnitude = minor.magnitude
        let perMajor = UInt64(currency.minorUnitsPerMajor)
        let major = magnitude / perMajor
        let fraction = magnitude % perMajor

        var number = grouped(major)
        if currency.minorDigits > 0 && (fraction != 0 || alwaysShowFraction) {
            let digits = String(fraction)
            number += decimalSeparator + String(repeating: "0", count: currency.minorDigits - digits.count) + digits
        }

        let body = prefix + number
        switch sign {
        case .never:
            return body
        case .automatic:
            return minor < 0 ? Self.minus + body : body
        case .always:
            if minor == 0 { return body }
            return (minor < 0 ? Self.minus : "+") + body
        }
    }

    /// Short form for chart axes: `950`, `12K`, `1.4M`. No symbol.
    public func compact(_ minor: Int64) -> String {
        let major = Double(minor) / Double(currency.minorUnitsPerMajor)
        let magnitude = abs(major)
        let sign = major < 0 ? Self.minus : ""
        func trimmed(_ value: Double) -> String {
            let text = String(format: value < 10 ? "%.1f" : "%.0f", value)
            return text.hasSuffix(".0") ? String(text.dropLast(2)) : text
        }
        switch magnitude {
        case 1_000_000_000...: return sign + trimmed(magnitude / 1_000_000_000) + "B"
        case 1_000_000...: return sign + trimmed(magnitude / 1_000_000) + "M"
        case 1_000...: return sign + trimmed(magnitude / 1_000) + "K"
        default: return sign + String(format: "%.0f", magnitude)
        }
    }

    /// The amount as the user would type it back into a field: `1250.5`.
    public func editableString(_ minor: Int64) -> String {
        let perMajor = currency.minorUnitsPerMajor
        let major = minor / perMajor
        let fraction = abs(minor % perMajor)
        guard fraction != 0 else { return String(major) }
        var digits = String(fraction)
        digits = String(repeating: "0", count: currency.minorDigits - digits.count) + digits
        while digits.hasSuffix("0") { digits.removeLast() }
        return "\(major).\(digits)"
    }

    private var prefix: String {
        // Letter symbols ("Rs", "AED") read better with a space; glyphs ("$", "€") without.
        let isWordLike = currency.symbol.unicodeScalars.allSatisfy { CharacterSet.letters.contains($0) }
        return isWordLike ? currency.symbol + "\u{00A0}" : currency.symbol
    }

    private func grouped(_ value: UInt64) -> String {
        let digits = Array(String(value))
        var result = ""
        for (index, digit) in digits.enumerated() {
            if index > 0 && (digits.count - index) % 3 == 0 { result += groupingSeparator }
            result.append(digit)
        }
        return result
    }
}

/// Turns what the user typed into integer minor units.
public enum AmountParser {
    public enum Failure: Error, Equatable {
        case empty
        case notANumber
        case tooManyDecimals(allowed: Int)
        case notPositive
        case tooLarge
    }

    /// Largest accepted amount in major units. Keeps every sum far from Int64 overflow.
    public static let maximumMajor: Int64 = 999_999_999_999

    public static func parse(_ text: String, currency: Currency, locale: Locale = .current) -> Result<Int64, Failure> {
        var cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.isEmpty { return .failure(.empty) }

        if cleaned.hasPrefix(currency.symbol) { cleaned.removeFirst(currency.symbol.count) }
        if cleaned.uppercased().hasPrefix(currency.code) { cleaned.removeFirst(currency.code.count) }
        if cleaned.hasPrefix("-") || cleaned.hasPrefix(MoneyFormatter.minus) { return .failure(.notPositive) }

        let decimal = Character(locale.decimalSeparator ?? ".")
        let grouping = locale.groupingSeparator ?? ","
        cleaned = cleaned
            .replacingOccurrences(of: grouping, with: "")
            .replacingOccurrences(of: "\u{00A0}", with: "")
            .replacingOccurrences(of: " ", with: "")
        // Accept "." as a decimal point everywhere; most people type it regardless of region.
        if decimal != "." { cleaned = cleaned.replacingOccurrences(of: String(decimal), with: ".") }

        let pieces = cleaned.split(separator: ".", omittingEmptySubsequences: false)
        guard pieces.count <= 2,
              let wholeText = pieces.first,
              !(wholeText.isEmpty && (pieces.count == 1 || pieces[1].isEmpty)),
              wholeText.allSatisfy(\.isASCIIDigit),
              pieces.count == 1 || pieces[1].allSatisfy(\.isASCIIDigit)
        else { return .failure(.notANumber) }

        let fractionText = pieces.count == 2 ? String(pieces[1]) : ""
        if fractionText.count > currency.minorDigits {
            // Allow trailing zeros such as "450.00" for a zero-decimal currency.
            let significant = fractionText.dropFirst(currency.minorDigits)
            if !significant.allSatisfy({ $0 == "0" }) { return .failure(.tooManyDecimals(allowed: currency.minorDigits)) }
        }

        guard wholeText.count <= 12, let major = Int64(wholeText.isEmpty ? "0" : String(wholeText)) else {
            return .failure(.tooLarge)
        }
        if major > maximumMajor { return .failure(.tooLarge) }

        let padded = (fractionText + String(repeating: "0", count: currency.minorDigits)).prefix(currency.minorDigits)
        let minorPart = Int64(padded) ?? 0
        let total = major * currency.minorUnitsPerMajor + minorPart
        return total > 0 ? .success(total) : .failure(.notPositive)
    }
}

extension AmountParser.Failure: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .empty: return "Enter an amount."
        case .notANumber: return "That doesn't look like an amount. Use digits only, like 450 or 1,250.50."
        case .tooManyDecimals(let allowed):
            return allowed == 0 ? "This currency doesn't use decimals." : "Use at most \(allowed) digits after the decimal point."
        case .notPositive: return "The amount must be more than zero."
        case .tooLarge: return "That amount is too large."
        }
    }
}

private extension Character {
    var isASCIIDigit: Bool { ("0"..."9").contains(self) }
}
