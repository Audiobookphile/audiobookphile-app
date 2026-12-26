//
//  FormattersTests.swift
//  AudiobookphileTests
//

import XCTest
import Foundation
@testable import Audiobookphile

/// The shared singleton formatters. Assertions are environment-independent:
/// `isoDay` is pinned to en_US_POSIX + the current time zone (build the
/// components in the same zone the formatter uses), while the template-based
/// and byte-size formatters follow the device locale, so those cases skip on
/// non-English simulators instead of inventing locale fixtures.
final class FormattersTests: XCTestCase {

    /// Builds `date` at noon in the formatter's own time zone (DST edges).
    private func noonDate(year: Int, month: Int, day: Int) -> Date? {
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        components.hour = 12
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone.current
        return calendar.date(from: components)
    }

    func testIsoDayBucketsANoonDate() throws {
        let date = try XCTUnwrap(noonDate(year: 2026, month: 3, day: 14))
        XCTAssertEqual(Formatters.isoDay.string(from: date), "2026-03-14")
        // Round-trips through the formatter's own parse.
        let parsed = try XCTUnwrap(Formatters.isoDay.date(from: "2026-03-14"))
        XCTAssertEqual(Formatters.isoDay.string(from: parsed), "2026-03-14")
    }

    func testIsoDayBucketsAcrossDecades() {
        for (year, month) in [(1999, 12), (2011, 1), (2020, 6), (2026, 12)] {
            guard let date = noonDate(year: year, month: month, day: 15) else {
                XCTFail("could not build \(year)-\(month)-15")
                continue
            }
            XCTAssertEqual(Formatters.isoDay.string(from: date), "\(year)-\(String(format: "%02d", month))-15")
        }
    }

    func testWeekdayShortIsMonAndStable() throws {
        // 2026-12-14 is a Monday regardless of locale; noon avoids zone edges.
        let date = try XCTUnwrap(noonDate(year: 2026, month: 12, day: 14))
        let formatted = Formatters.weekdayShort.string(from: date)
        guard Locale.current.language.languageCode?.identifier == "en" else {
            throw XCTSkip("template-based weekday follows the device locale; asserted only under en")
        }
        XCTAssertEqual(formatted, "Mon")
        XCTAssertEqual(formatted.count, 3)
        // Shared-instance reads must be idempotent (thread-safe-for-reading).
        XCTAssertEqual(Formatters.weekdayShort.string(from: date), formatted)
    }

    func testByteCountUsesGigabytesForLargeDownloads() throws {
        guard Locale.current.language.languageCode?.identifier == "en" else {
            throw XCTSkip("ByteCountFormatter output is locale-formatted; asserted only under en")
        }
        // 1.6 GB / 2.5 MB in bytes; .file count style + MB/GB allowed units.
        let gigabyte = Formatters.byteCount.string(fromByteCount: 1_600_000_000)
        XCTAssertTrue(gigabyte.contains("GB"), "expected GB in '\(gigabyte)'")
        let megabyte = Formatters.byteCount.string(fromByteCount: 2_500_000)
        XCTAssertTrue(megabyte.contains("MB"), "expected MB in '\(megabyte)'")
    }
}
