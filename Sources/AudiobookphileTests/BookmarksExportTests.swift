//
//  BookmarksExportTests.swift
//  AudiobookphileTests
//

import XCTest
@testable import Audiobookphile

@MainActor
final class BookmarksExportTests: XCTestCase {

    func testBookmarksMarkdownExport() throws {
        let session = UpstreamTestSupport.makeSession(
            id: "sess-1",
            displayTitle: "The Great Gatsby",
            displayAuthor: "F. Scott Fitzgerald",
            duration: 1800
        )
        let vm = AudioPlayerViewModel(session: session)
        let bookmark = Bookmark(id: "bm-1", userId: "usr-1", libraryItemId: "item-1", timePos: 125, title: "Green Light", note: "Resilience and hope.")
        AudioPlayerService.shared.bookmarks = [bookmark]

        let exported = vm.exportBookmarksMarkdown()
        XCTAssertTrue(exported.contains("# Bookmarks for The Great Gatsby"))
        XCTAssertTrue(exported.contains("Author: F. Scott Fitzgerald"))
        XCTAssertTrue(exported.contains("Green Light"))
        XCTAssertTrue(exported.contains("> Resilience and hope."))
    }
}
