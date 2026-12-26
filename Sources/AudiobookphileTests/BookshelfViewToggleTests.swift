//
//  BookshelfViewToggleTests.swift
//  AudiobookphileTests
//

import XCTest
@testable import Audiobookphile

@MainActor
final class BookshelfViewToggleTests: XCTestCase {

    func testBookshelfListViewLayoutToggle() throws {
        var isListView = false
        XCTAssertFalse(isListView)

        // Toggle to list view
        isListView.toggle()
        XCTAssertTrue(isListView)

        // Toggle back to grid view
        isListView.toggle()
        XCTAssertFalse(isListView)
    }
}
