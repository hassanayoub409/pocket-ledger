import PocketLedgerCore
import XCTest

final class MoneyAndValidationTests: XCTestCase {
    private let english = Locale(identifier: "en_US_POSIX")

    func testParsingAmounts() {
        func parse(_ text: String) -> Result<Int64, AmountParser.Failure> {
            AmountParser.parse(text, currency: pkr, locale: english)
        }
        XCTAssertEqual(parse("450"), .success(45_000))
        XCTAssertEqual(parse("1,250.5"), .success(125_050))
        XCTAssertEqual(parse(" Rs 2,000 "), .success(200_000))
        XCTAssertEqual(parse(".75"), .success(75))
        XCTAssertEqual(parse(""), .failure(.empty))
        XCTAssertEqual(parse("0"), .failure(.notPositive))
        XCTAssertEqual(parse("-50"), .failure(.notPositive))
        XCTAssertEqual(parse("12.345"), .failure(.tooManyDecimals(allowed: 2)))
        XCTAssertEqual(parse("12.3.4"), .failure(.notANumber))
        XCTAssertEqual(parse("abc"), .failure(.notANumber))
        XCTAssertEqual(parse("9999999999999"), .failure(.tooLarge))
    }

    func testZeroDecimalCurrency() {
        let yen = Currency(code: "JPY", symbol: "¥", minorDigits: 0)
        XCTAssertEqual(AmountParser.parse("1200", currency: yen, locale: english), .success(1_200))
        XCTAssertEqual(AmountParser.parse("1200.00", currency: yen, locale: english), .success(1_200))
        XCTAssertEqual(AmountParser.parse("1200.5", currency: yen, locale: english), .failure(.tooManyDecimals(allowed: 0)))
        XCTAssertEqual(MoneyFormatter(currency: yen, locale: english).string(1_200), "¥1,200")
    }

    func testFormatting() {
        let formatter = MoneyFormatter(currency: pkr, locale: english)
        XCTAssertEqual(formatter.string(rs(15_350)), "Rs\u{00A0}15,350")
        XCTAssertEqual(formatter.string(45_050), "Rs\u{00A0}450.50")
        XCTAssertEqual(formatter.string(rs(-350)), "\u{2212}Rs\u{00A0}350")
        XCTAssertEqual(formatter.string(rs(350), sign: .always), "+Rs\u{00A0}350")
        XCTAssertEqual(formatter.string(rs(-350), sign: .never), "Rs\u{00A0}350")
        XCTAssertEqual(formatter.string(0), "Rs\u{00A0}0")
        XCTAssertEqual(formatter.compact(rs(12_400)), "12K")
        XCTAssertEqual(formatter.compact(rs(1_400_000)), "1.4M")
        XCTAssertEqual(formatter.editableString(125_050), "1250.5")

        let dollars = MoneyFormatter(currency: CurrencyCatalog.currency(code: "USD"), locale: english)
        XCTAssertEqual(dollars.string(1_999), "$19.99")
    }

    func testRejectsZeroOrNegativeAmounts() {
        let h = LedgerHarness()
        for amount: Int64 in [0, -100] {
            XCTAssertThrowsLedgerError(try h.ledger.save(Entry(kind: .expense, amount: amount, date: day("2026-12-10"))), .amountNotPositive)
        }
    }

    func testCategoryMustFitTheEntry() {
        let h = LedgerHarness()
        let allowance = h.category("Allowance", .income)
        let entry = Entry(kind: .expense, amount: rs(10), date: day("2026-12-10"), categoryID: allowance.id)
        XCTAssertThrowsLedgerError(try h.ledger.save(entry), .categoryDoesNotFit)
    }

    func testDeactivatedCategoryStaysOnOldEntries() throws {
        var h = LedgerHarness()
        let lunch = try h.record(.expense, rs(450), category: "Food")
        var food = h.category("Food")
        food.isActive = false
        h.apply(try h.ledger.save(food))

        XCTAssertEqual(h.ledger.category(h.ledger.entry(lunch.id)?.categoryID)?.name, "Food")
        XCTAssertFalse(h.ledger.categories(for: .expense).contains { $0.id == food.id })

        // Old entries can still be edited without losing the category…
        var edited = h.ledger.entry(lunch.id)!
        edited.amount = rs(500)
        XCTAssertNoThrow(try h.ledger.save(edited))
        // …but new ones can't pick it.
        XCTAssertThrowsLedgerError(try h.ledger.save(Entry(kind: .expense, amount: rs(1), date: day("2026-12-10"), categoryID: food.id)),
                                   .categoryInactive)
        XCTAssertThrowsLedgerError(try h.ledger.deleteCategory(food.id), .categoryInUse)
    }

    func testCategoryNamesAreUniquePerKind() {
        let h = LedgerHarness()
        XCTAssertThrowsLedgerError(try h.ledger.save(LedgerCategory(name: " food ", kind: .expense, icon: "cart", sortOrder: 99)), .duplicateName)
        XCTAssertNoThrow(try h.ledger.save(LedgerCategory(name: "Food", kind: .income, icon: "cart", sortOrder: 99)))
    }

    func testCurrencyLocksOnceMoneyIsRecorded() throws {
        var h = LedgerHarness()
        var settings = h.ledger.settings
        settings.currency = CurrencyCatalog.currency(code: "USD")
        XCTAssertNoThrow(try h.ledger.update(settings))

        try h.record(.expense, rs(1))
        XCTAssertThrowsLedgerError(try h.ledger.update(settings), .currencyLocked)
    }

    func testLocalDateRoundTrip() {
        XCTAssertEqual(LocalDate(isoString: "2026-02-03")?.isoString, "2026-02-03")
        XCTAssertNil(LocalDate(isoString: "2026-13-01"))
        XCTAssertEqual(day("2026-01-31").adding(days: 1), day("2026-02-01"))
        XCTAssertEqual(day("2026-12-01").days(until: day("2026-12-15")), 14)
    }
}
