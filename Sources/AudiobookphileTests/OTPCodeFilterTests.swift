//
//  OTPCodeFilterTests.swift
//  AudiobookphileTests
//

import Testing
@testable import Audiobookphile

/// Locks the digit-normalization policy shared by all six 2FA code fields.
/// The cap MUST count UTF-16 code units (the way the transpiled Kotlin side
/// counts) so both platforms accept or refuse the same pasted input.
@Suite struct OTPCodeFilterTests {

    @Test func keepsDigitsOnly() {
        #expect(OTPCodeFilter.normalized("12a34b", maxDigits: 8) == "1234")
    }

    @Test func capsAtMaxDigits() {
        #expect(OTPCodeFilter.normalized("123456789012", maxDigits: 6) == "123456")
        #expect(OTPCodeFilter.normalized("12345678", maxDigits: 8) == "12345678")
    }

    @Test func emptyAndDegenerateInputs() {
        #expect(OTPCodeFilter.normalized("", maxDigits: 6).isEmpty)
        #expect(OTPCodeFilter.normalized("abcdef", maxDigits: 6).isEmpty)
        #expect(OTPCodeFilter.normalized("123456789", maxDigits: 0).isEmpty)
        #expect(OTPCodeFilter.normalized("123", maxDigits: -1).isEmpty)
    }

    @Test func unitBudgetRefusesAstralDigitsThatWouldOverflow() {
        // Osmanya digit "𐒡" (U+104A1) isNumber == true and costs a surrogate
        // pair (2 UTF-16 code units) — the same emphasis the Kotlin side sees.
        // "11𐒡" with a 3-unit cap: dropping it whole (never splitting a
        // surrogate pair) keeps the result at exactly 2 units.
        #expect(OTPCodeFilter.normalized("11\u{104A1}", maxDigits: 3) == "11")
        #expect(OTPCodeFilter.normalized("11\u{104A1}", maxDigits: 4) == "11\u{104A1}")
        #expect(OTPCodeFilter.normalized("11\u{104A1}", maxDigits: 4).utf16.count == 4)
    }

    @Test func nonNumericAstralCharactersAreFilteredOut() {
        // 🎵 (U+1F3B5) is astral-plane but NOT a number — the digits-only
        // filter drops it before the cap is ever consulted.
        #expect(OTPCodeFilter.normalized("1\u{1F3B5}2", maxDigits: 2) == "12")
    }

    @Test func nonAsciiNumeralsPreservedUpToCap() {
        // Arabic-Indic digits were historically accepted ($0.isNumber); the
        // policy must still cap them identically.
        #expect(OTPCodeFilter.normalized("\u{0661}\u{0662}\u{0663}\u{0664}\u{0665}\u{0666}\u{0667}", maxDigits: 6)
            .utf16.count == 6)
    }

    @Test func pasteBehaviorMatchesPrefixCapExactly() {
        #expect(OTPCodeFilter.normalized("  9 9 9 9 9 9 9 9  ", maxDigits: 8) == "99999999")
        #expect(OTPCodeFilter.normalized("0", maxDigits: 1) == "0")
    }
}
