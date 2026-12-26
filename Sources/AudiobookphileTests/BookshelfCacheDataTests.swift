//
//  BookshelfCacheDataTests.swift
//  AudiobookphileTests
//

import XCTest
@testable import Audiobookphile

@MainActor
final class BookshelfCacheDataTests: XCTestCase {

    func testBookshelfCacheDataDecodesLegacySnapshotWithoutTimestamp() throws {
        let legacy = "{\"books\":[],\"total\":3,\"page\":0}"
        let decoded = try JSONDecoder().decode(
            BookshelfViewModel.BookshelfCacheData.self,
            from: Data(legacy.utf8)
        )
        XCTAssertEqual(decoded.total, 3)
        XCTAssertEqual(decoded.page, 0)
        XCTAssertNil(decoded.fetchedAt)

        let stamped = BookshelfViewModel.BookshelfCacheData(books: [], total: 1, page: 0, fetchedAt: Date())
        let roundTrip = try JSONDecoder().decode(
            BookshelfViewModel.BookshelfCacheData.self,
            from: JSONEncoder().encode(stamped)
        )
        XCTAssertNotNil(roundTrip.fetchedAt)
    }
}
