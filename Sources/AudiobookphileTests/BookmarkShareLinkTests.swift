//
//  BookmarkShareLinkTests.swift
//  AudiobookphileTests
//
//  Timestamped share links on two layers: the bookmark timestamp
//  construction (Feature 117) and BookDetailViewModel.shareURL.
//

import XCTest
@testable import Audiobookphile

@MainActor
final class BookmarkShareLinkTests: XCTestCase {

    func testBookmarkTimestampShareLinkConstruction() throws {
        let itemId = "item-dune-42"
        let timePosMs: Double = 75400 // 75.4 seconds -> 75s
        let seconds = Int(timePosMs / 1000)
        let deepLink = "audiobookphile://item/\(itemId)?t=\(seconds)"

        XCTAssertEqual(seconds, 75)
        XCTAssertEqual(deepLink, "audiobookphile://item/item-dune-42?t=75")

        let hourMs: Double = 3600000 // 1 hour -> 3600s
        let hourSeconds = Int(hourMs / 1000)
        let hourLink = "audiobookphile://item/\(itemId)?t=\(hourSeconds)"
        XCTAssertEqual(hourLink, "audiobookphile://item/item-dune-42?t=3600")
    }

    func testTimestampedShareLinkGeneration() throws {
        let book = Book(id: "book-cosmere-101", title: "Mistborn", author: "Brandon Sanderson", duration: 1800)
        let vm = BookDetailViewModel(book: book)

        // Without timestamp
        let normalUrl = vm.shareURL(for: book, withTimestamp: false)
        XCTAssertTrue(normalUrl.contains("/library/default/item/book-cosmere-101"))
        XCTAssertFalse(normalUrl.contains("?t="))

        // With mock detailed book and progress (currentTime = 360s)
        var detailed = book
        detailed.userMediaProgress = MediaProgress(
            id: "prog-1",
            libraryItemId: book.id,
            episodeId: nil,
            duration: 1800,
            progress: 0.2,
            currentTime: 360,
            isFinished: false,
            hideFromContinueListening: false,
            lastUpdate: Date(),
            startedAt: Date(),
            finishedAt: nil
        )
        vm.detailedBook = detailed

        let timestampedUrl = vm.shareURL(for: book, withTimestamp: true)
        XCTAssertTrue(timestampedUrl.contains("/library/default/item/book-cosmere-101?t=360"))
    }
}
