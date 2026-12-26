//
//  AuthorDetailViewModelTests.swift
//  AudiobookphileTests
//

import XCTest
@testable import Audiobookphile

@MainActor
final class AuthorDetailViewModelTests: XCTestCase {

    func testAuthorDetailViewModelLoading() async throws {
        let mockService = MockLibraryService()
        let vm = AuthorDetailViewModel(authorName: "Andy Weir", libraryId: "mock-lib", service: mockService)

        XCTAssertTrue(vm.isLoading)
        XCTAssertTrue(vm.books.isEmpty)
        XCTAssertEqual(vm.initials, "AW")

        await vm.loadAuthor()

        XCTAssertFalse(vm.isLoading)
        XCTAssertFalse(vm.books.isEmpty)
        XCTAssertNotNil(vm.authorSummary)
        XCTAssertTrue(vm.totalDuration > 0)
        XCTAssertFalse(vm.totalDurationFormatted.isEmpty)
        XCTAssertTrue(vm.bookCountText.contains("Audiobook"))
    }
}
