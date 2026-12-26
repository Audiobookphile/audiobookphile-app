//
//  PersonalizedShelfCacheTests.swift
//  AudiobookphileTests
//

import XCTest
@testable import Audiobookphile

@MainActor
final class PersonalizedShelfCacheTests: XCTestCase {

    func testPersonalizedShelfCacheCoalescesRepeatedFetches() async throws {
        let cache = PersonalizedShelfCache()
        let counter = ShelfFetchCounter()
        let shelf = PersonalizedShelf(
            id: "continue-listening",
            label: "Continue Listening",
            labelStringKey: "LabelContinueListening",
            type: "book",
            entities: [],
            total: 0
        )

        let first = try await cache.shelves(libraryId: "cache-test-lib") {
            await counter.increment()
            return [shelf]
        }
        let second = try await cache.shelves(libraryId: "cache-test-lib") {
            await counter.increment()
            return [shelf]
        }

        XCTAssertEqual(first.count, 1)
        XCTAssertEqual(second.count, 1)
        let fetchCount = await counter.value
        XCTAssertEqual(fetchCount, 1)
    }
}
