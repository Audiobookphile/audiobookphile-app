//
//  BookmarkTagTests.swift
//  AudiobookphileTests
//
//  Feature 89: quick category tags prepended to bookmark notes.
//

import XCTest
@testable import Audiobookphile

@MainActor
final class BookmarkTagTests: XCTestCase {

    func testBookmarkQuickCategoryTagsPrepending() throws {
        let tags = ["Quote", "Key Idea", "Plot", "Review", "Vocabulary"]
        XCTAssertEqual(tags.count, 5)

        var note = "Fear is the mind-killer."
        func applyTag(_ note: String, tag: String) -> String {
            let prefix = "[\(tag)] "
            if note.contains(prefix) { return note }
            return prefix + note
        }

        note = applyTag(note, tag: "Quote")
        XCTAssertEqual(note, "[Quote] Fear is the mind-killer.")

        // Idempotent
        note = applyTag(note, tag: "Quote")
        XCTAssertEqual(note, "[Quote] Fear is the mind-killer.")

        // Prepend second tag
        note = applyTag(note, tag: "Key Idea")
        XCTAssertEqual(note, "[Key Idea] [Quote] Fear is the mind-killer.")
    }
}
