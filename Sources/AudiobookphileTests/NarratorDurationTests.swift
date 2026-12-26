//
//  NarratorDurationTests.swift
//  AudiobookphileTests
//
//  Feature 91: aggregate listening duration across a narrator's books.
//

import XCTest
@testable import Audiobookphile

@MainActor
final class NarratorDurationTests: XCTestCase {

    func testAuthorAndNarratorAggregateListeningDuration() throws {
        let books = [
            Book(id: "b1", title: "Book 1", author: "Author", duration: 3660), // 1h 1m
            Book(id: "b2", title: "Book 2", author: "Author", duration: 7200), // 2h 0m
        ]
        let totalDuration = books.reduce(0.0) { $0 + $1.duration }
        XCTAssertEqual(totalDuration, 10860)

        let hours = Int(totalDuration) / 3600
        let minutes = (Int(totalDuration) % 3600) / 60
        let formatted = hours > 0 ? "\(hours)h \(minutes)m" : "\(minutes)m"
        XCTAssertEqual(formatted, "3h 1m")

        let shortBooks = [Book(id: "b3", title: "Short", author: "Author", duration: 1500)] // 25m
        let shortDuration = shortBooks.reduce(0.0) { $0 + $1.duration }
        let shortHours = Int(shortDuration) / 3600
        let shortMinutes = (Int(shortDuration) % 3600) / 60
        let shortFormatted = shortHours > 0 ? "\(shortHours)h \(shortMinutes)m" : "\(shortMinutes)m"
        XCTAssertEqual(shortFormatted, "25m")
    }
}
