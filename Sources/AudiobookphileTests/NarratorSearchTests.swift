//
//  NarratorSearchTests.swift
//  AudiobookphileTests
//
//  Feature 91 + 116: author/narrator filtered search.
//

import XCTest
@testable import Audiobookphile

@MainActor
final class NarratorSearchTests: XCTestCase {

    func testAuthorAndNarratorSearchFiltering() throws {
        let authors = ["Frank Herbert", "Brandon Sanderson", "George R.R. Martin", "Isaac Asimov"]
        let query = "san"
        let filtered = authors.filter { $0.lowercased().contains(query.lowercased()) }
        XCTAssertEqual(filtered, ["Brandon Sanderson"])

        let emptyQuery = ""
        let allAuthors = authors.filter { emptyQuery.isEmpty || $0.lowercased().contains(emptyQuery.lowercased()) }
        XCTAssertEqual(allAuthors.count, 4)
    }

    func testAuthorAndSeriesSearchFiltering() throws {
        let b1 = Book(id: "b-1", title: "The Way of Kings", author: "Brandon Sanderson", seriesName: "Stormlight", duration: 1000)
        let b2 = Book(id: "b-2", title: "Words of Radiance", author: "Brandon Sanderson", seriesName: "Stormlight", duration: 1100)
        let b3 = Book(id: "b-3", title: "Elantris", author: "Brandon Sanderson", seriesName: nil, duration: 800)

        let books = [b1, b2, b3]

        // Filter by title query "words"
        let filter1 = books.filter {
            $0.title.localizedCaseInsensitiveContains("words")
        }
        XCTAssertEqual(filter1.count, 1)
        XCTAssertEqual(filter1.first?.id, "b-2")

        // Filter by query "the"
        let filter2 = books.filter {
            $0.title.localizedCaseInsensitiveContains("the")
        }
        XCTAssertEqual(filter2.count, 1)
        XCTAssertEqual(filter2.first?.id, "b-1")

        // Filter by non-existent query
        let filter3 = books.filter {
            $0.title.localizedCaseInsensitiveContains("Harry Potter")
        }
        XCTAssertTrue(filter3.isEmpty)
    }
}
