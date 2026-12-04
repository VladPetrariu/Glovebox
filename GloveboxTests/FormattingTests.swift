import Foundation
import Testing
@testable import Glovebox

@Suite("Number input and intervals")
struct FormattingTests {
    @Test func groupsDigitsForTheLocale() {
        #expect(NumberInput.format("148000") == 148_000.formatted())
        #expect(NumberInput.format("") == "")
        #expect(NumberInput.format("abc") == "")
    }

    @Test func readsNumbersBackIgnoringSeparators() {
        #expect(NumberInput.value("148,000") == 148_000)
        #expect(NumberInput.value("148 000") == 148_000)
        #expect(NumberInput.value("148.000") == 148_000)
        #expect(NumberInput.value("") == nil)
        #expect(NumberInput.value("km") == nil)
    }

    @Test func keepsAtMostSevenDigits() {
        #expect(NumberInput.value("123456789") == 1_234_567)
        #expect(NumberInput.value("12345", maxDigits: 3) == 123)
    }

    @Test func acceptsDigitsFromOtherScripts() {
        #expect(NumberInput.value("١٤٨٠٠٠") == 148_000)  // Arabic-Indic
        #expect(Character("७").digitValue == 7)  // Devanagari
        #expect(Character("Ⅻ").digitValue == nil)  // a numeral, but not a single digit
        #expect(Character("½").digitValue == nil)
    }

    @Test func describesIntervals() {
        let oil = Interval.every(km: 8_000, miles: 5_000, months: 6)
        #expect(oil.describe(in: .km) == "Every \(8_000.formatted()) km or 6 months")
        #expect(oil.describe(in: .mi) == "Every \(5_000.formatted()) mi or 6 months")
        #expect(Interval.every(months: 1).describe(in: .km) == "Every month")
        #expect(Interval.every(months: 12).describe(in: .km) == "Every year")
        #expect(Interval.every(months: 24).describe(in: .km) == "Every 2 years")
        #expect(Interval.every(km: 10_000, miles: 6_000).describe(in: .km) == "Every \(10_000.formatted()) km")
    }
}
