#if !SKIP
import Foundation
import Testing
@testable import Audiobookphile

/// Locks the wire contract for collapsed multi-part cards: when the server
/// folds discs / volumes / parts / series into one representative item it
/// attaches `groupedItems`, and the app must decode that list (and tolerate
/// its absence on ordinary books).
@Suite("Collapsed group decoding")
struct CollapsedGroupDecodingTests {

    private let collapsedJSON = """
    {
      "id": "book-1",
      "media": {
        "metadata": { "title": "Last Words" },
        "duration": 3600
      },
      "groupedItems": [
        { "id": "p1", "title": "Last Words Disc 1", "numTracks": 13, "duration": 600, "sequence": "1" },
        { "id": "p2", "title": "Last Words Disc 2", "numTracks": 14, "duration": 700, "sequence": "2" }
      ]
    }
    """

    private let plainJSON = """
    { "id": "book-2", "media": { "metadata": { "title": "Solo Book" } } }
    """

    @Test("A collapsed card decodes its parts list")
    func decodesGroupedItems() throws {
        let data = Data(collapsedJSON.utf8)
        let book = try JSONDecoder().decode(Book.self, from: data)
        #expect(book.groupedItems?.count == 2)
        #expect(book.groupedItems?.first?.title == "Last Words Disc 1")
        #expect(book.groupedItems?.first?.numTracks == 13)
        #expect(book.groupedItems?.last?.sequence == "2")
    }

    @Test("A plain book has no grouped items")
    func plainBookHasNoGroups() throws {
        let data = Data(plainJSON.utf8)
        let book = try JSONDecoder().decode(Book.self, from: data)
        #expect(book.groupedItems == nil)
    }
}
#endif
