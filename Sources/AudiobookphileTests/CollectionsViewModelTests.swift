//
//  CollectionsViewModelTests.swift
//  AudiobookphileTests
//

import XCTest
@testable import Audiobookphile

@MainActor
final class CollectionsViewModelTests: XCTestCase {

    func testCollectionsViewModelLoading() async throws {
        let vm = CollectionsViewModel()

        XCTAssertTrue(vm.collections.isEmpty)
        XCTAssertTrue(vm.playlists.isEmpty)

        await vm.loadData(libraryId: "mock-lib", isAuthenticated: false, type: .collections)
        // Signed-out sessions must never fabricate demo collections/playlists.
        XCTAssertTrue(vm.collections.isEmpty)
        XCTAssertTrue(vm.playlists.isEmpty)
        XCTAssertFalse(vm.isLoading)

        await vm.loadData(libraryId: "mock-lib", isAuthenticated: false, type: .playlists)
        XCTAssertTrue(vm.playlists.isEmpty)
        XCTAssertFalse(vm.isLoading)

        await vm.loadData(libraryId: nil, isAuthenticated: true, type: .series)
        XCTAssertTrue(vm.series.isEmpty)
        XCTAssertFalse(vm.isLoading)
    }
}
