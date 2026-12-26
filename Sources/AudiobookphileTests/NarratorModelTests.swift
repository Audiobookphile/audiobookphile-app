//
//  NarratorModelTests.swift
//  AudiobookphileTests
//
//  Feature 90: selected narrator info identity.
//

import XCTest
@testable import Audiobookphile

@MainActor
final class NarratorModelTests: XCTestCase {

    func testSelectedNarratorInfoModel() throws {
        let dummyBook = Book(id: "book-1", title: "Dune", author: "Frank Herbert", duration: 7200)
        let info = SelectedNarratorInfo(name: "Scott Brick", books: [dummyBook])
        XCTAssertEqual(info.id, "Scott Brick")
        XCTAssertEqual(info.name, "Scott Brick")
        XCTAssertEqual(info.books.count, 1)
        XCTAssertEqual(info.books.first?.title, "Dune")
    }
}
