//
//  BookShareLinkTests.swift
//  AudiobookphileTests
//
//  Canonical share URL used by the book detail share sheet and the
//  "Copy Share Link" quick action on library cards.
//

import XCTest
@testable import Audiobookphile

final class BookShareLinkTests: XCTestCase {

    func testURLUsesServerLibraryAndItem() {
        let link = BookShareLink.url(
            serverURL: "https://books.example.com",
            libraryId: "lib-1",
            itemId: "item-42"
        )
        XCTAssertEqual(link, "https://books.example.com/library/lib-1/item/item-42")
    }

    func testURLTrimsTrailingSlashAndDefaultsLibrary() {
        let link = BookShareLink.url(
            serverURL: "https://books.example.com/",
            libraryId: nil,
            itemId: "item-7"
        )
        XCTAssertEqual(link, "https://books.example.com/library/default/item/item-7")
    }

    func testURLEmptyLibraryIdFallsBackToDefault() {
        let link = BookShareLink.url(
            serverURL: "https://books.example.com",
            libraryId: "",
            itemId: "item-7"
        )
        XCTAssertEqual(link, "https://books.example.com/library/default/item/item-7")
    }

    func testURLEmptyServerFallsBackToPublicSite() {
        let link = BookShareLink.url(serverURL: "", libraryId: "lib-1", itemId: "item-9")
        XCTAssertEqual(link, "https://audiobookphile.app/library/lib-1/item/item-9")
    }

    func testURLAppendsPositiveTimestamp() {
        let link = BookShareLink.url(
            serverURL: "https://books.example.com",
            libraryId: "lib-1",
            itemId: "item-9",
            timestamp: 125.9
        )
        XCTAssertEqual(link, "https://books.example.com/library/lib-1/item/item-9?t=125")
    }

    func testURLIgnoresZeroTimestamp() {
        let link = BookShareLink.url(
            serverURL: "https://books.example.com",
            libraryId: "lib-1",
            itemId: "item-9",
            timestamp: 0
        )
        XCTAssertEqual(link, "https://books.example.com/library/lib-1/item/item-9")
    }
}
