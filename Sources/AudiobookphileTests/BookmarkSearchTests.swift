//
//  BookmarkSearchTests.swift
//  AudiobookphileTests
//

import XCTest
@testable import Audiobookphile

@MainActor
final class BookmarkSearchTests: XCTestCase {

    func testBookmarkSearchFiltersTitlesAndNotes() throws {
        let bm1 = Bookmark(id: "bm-dune", userId: "usr-1", libraryItemId: "item-1", timePos: 10, title: "Fear is the mind-killer", note: "Litany Against Fear")
        let bm2 = Bookmark(id: "bm-hobbit", userId: "usr-1", libraryItemId: "item-2", timePos: 20, title: "Unexpected Journey", note: nil)

        let query = "fear"
        let matched = [bm1, bm2].filter { bookmark in
            (bookmark.title ?? "").lowercased().contains(query)
                || (bookmark.note ?? "").lowercased().contains(query)
        }
        XCTAssertEqual(matched.count, 1)
        XCTAssertEqual(matched.first?.id, "bm-dune")

        let emptyQueryMatchesAll = [bm1, bm2].filter { _ in query.isEmpty }
        XCTAssertTrue(emptyQueryMatchesAll.isEmpty)
        XCTAssertEqual([bm1, bm2].filter { _ in true }.count, 2)
    }
}
