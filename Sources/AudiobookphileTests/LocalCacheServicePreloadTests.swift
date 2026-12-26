//
//  LocalCacheServicePreloadTests.swift
//  AudiobookphileTests
//

import XCTest
@testable import Audiobookphile

@MainActor
final class LocalCacheServicePreloadTests: XCTestCase {

    func testLocalCacheServiceSynchronousPreloadRoundTrip() async throws {
        let service = LocalCacheService.shared
        let key = "startup_preload_test_key"
        let payload = ["one", "two", "three"]

        await service.save(payload, forKey: key)
        // The synchronous preload path (used on the first cold-start frame)
        // must return the same value the async load would.
        let syncLoaded = service.loadSync(forKey: key, as: [String].self)
        XCTAssertEqual(syncLoaded, payload)

        await service.clear(forKey: key)
        XCTAssertNil(service.loadSync(forKey: key, as: [String].self))
    }
}
