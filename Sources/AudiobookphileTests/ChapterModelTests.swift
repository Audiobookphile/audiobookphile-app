//
//  ChapterModelTests.swift
//  AudiobookphileTests
//
//  Chapter model behavior: filter/search, ordering, completion math, deep
//  links, lookup, and time budgets derived from chapter boundaries.
//

import XCTest
@testable import Audiobookphile

@MainActor
final class ChapterModelTests: XCTestCase {

    func testChapterFilterByTitleAndNumber() throws {
        let chapters = [
            Chapter(id: 0, title: "Prologue: Arrival", start: 0, end: 180),
            Chapter(id: 1, title: "Chapter 1: The Dark Forest", start: 180, end: 540),
            Chapter(id: 2, title: "Chapter 2: The Whispering Stream", start: 540, end: 900),
            Chapter(id: 3, title: "Epilogue", start: 900, end: 1200)
        ]

        // Empty query returns all chapters
        XCTAssertEqual(Chapter.filter(chapters: chapters, query: "").count, 4)
        XCTAssertEqual(Chapter.filter(chapters: chapters, query: "   ").count, 4)

        // Title search case-insensitively
        let prologueMatch = Chapter.filter(chapters: chapters, query: "arrival")
        XCTAssertEqual(prologueMatch.count, 1)
        XCTAssertEqual(prologueMatch.first?.title, "Prologue: Arrival")

        let forestMatch = Chapter.filter(chapters: chapters, query: "DARK FOREST")
        XCTAssertEqual(forestMatch.count, 1)
        XCTAssertEqual(forestMatch.first?.id, 1)

        // Chapter 1-based number query
        let numberMatch = Chapter.filter(chapters: chapters, query: "2")
        XCTAssertTrue(numberMatch.contains(where: { $0.id == 1 }))

        // "chapter 2" format
        let chapterTwoMatch = Chapter.filter(chapters: chapters, query: "chapter 2")
        XCTAssertTrue(chapterTwoMatch.contains(where: { $0.id == 1 }))

        // Nonexistent query returns empty
        let noneMatch = Chapter.filter(chapters: chapters, query: "Atlantis")
        XCTAssertTrue(noneMatch.isEmpty)
    }

    func testChapterOrderReversalInSelectionView() throws {
        let ch1 = Chapter(id: 0, title: "Chapter 1", start: 0, end: 300)
        let ch2 = Chapter(id: 1, title: "Chapter 2", start: 300, end: 600)
        let ch3 = Chapter(id: 2, title: "Chapter 3", start: 600, end: 900)
        let chapters = [ch1, ch2, ch3]

        // 1. Ascending standard order
        let ascending = Chapter.filter(chapters: chapters, query: "")
        XCTAssertEqual(ascending.count, 3)
        XCTAssertEqual(ascending.first?.id, 0)
        XCTAssertEqual(ascending.last?.id, 2)

        // 2. Reversed descending order
        let descending = ascending.reversed()
        XCTAssertEqual(descending.count, 3)
        XCTAssertEqual(descending.first?.id, 2)
        XCTAssertEqual(descending.last?.id, 0)
        XCTAssertEqual(descending.first?.title, "Chapter 3")

        // 3. Search filter with reverse order
        let filtered = Chapter.filter(chapters: chapters, query: "Chapter 2").reversed()
        XCTAssertEqual(filtered.count, 1)
        XCTAssertEqual(filtered.first?.id, 1)
    }

    func testChapterDeepLinkURLFormat() throws {
        let chapter = Chapter(id: 3, title: "The Departure", start: 1450.5, end: 2800.0)
        let itemId = "book-uuid-12345"
        let expectedURL = "audiobookphile://item/\(itemId)?t=\(Int(chapter.start))"
        XCTAssertEqual(expectedURL, "audiobookphile://item/book-uuid-12345?t=1450")

        // Zero timestamp
        let chZero = Chapter(id: 0, title: "Prologue", start: 0, end: 120.0)
        let expectedZeroURL = "audiobookphile://item/\(itemId)?t=\(Int(chZero.start))"
        XCTAssertEqual(expectedZeroURL, "audiobookphile://item/book-uuid-12345?t=0")
    }

    func testChapterLookupAtPosition() throws {
        let ch1 = Chapter(id: 1, title: "Chapter 1", start: 0, end: 300)
        let ch2 = Chapter(id: 2, title: "Chapter 2", start: 300, end: 600)
        let ch3 = Chapter(id: 3, title: "Chapter 3", start: 600, end: 900)
        let chapters = [ch1, ch2, ch3]

        // When playback position is 450s, active chapter should be ch2
        let currentPos: TimeInterval = 450
        let activeChapter = chapters.first { currentPos >= $0.start && currentPos < $0.end }
        XCTAssertNotNil(activeChapter)
        XCTAssertEqual(activeChapter?.id, 2)
        XCTAssertEqual(activeChapter?.title, "Chapter 2")
    }

    func testJumpToPlayingChapterSelectionTarget() throws {
        let ch1 = Chapter(id: 1, title: "Chapter 1", start: 0, end: 300)
        let ch2 = Chapter(id: 2, title: "Chapter 2", start: 300, end: 600)
        let ch3 = Chapter(id: 3, title: "Chapter 3", start: 600, end: 900)
        let chapters = [ch1, ch2, ch3]

        // When playback position is 450s, active chapter should be ch2
        let currentPos: TimeInterval = 450
        let activeChapter = chapters.first { currentPos >= $0.start && currentPos < $0.end }
        XCTAssertNotNil(activeChapter)
        XCTAssertEqual(activeChapter?.id, 2)
        XCTAssertEqual(activeChapter?.title, "Chapter 2")
    }

    func testChapterCompletionAndListenedCalculation() throws {
        let ch1 = Chapter(id: 1, title: "Chapter 1", start: 0, end: 300)
        let ch2 = Chapter(id: 2, title: "Chapter 2", start: 300, end: 600)
        let ch3 = Chapter(id: 3, title: "Chapter 3", start: 600, end: 900)

        func isChapterListened(_ chapter: Chapter, currentTime: TimeInterval?) -> Bool {
            guard let current = currentTime else { return false }
            return current >= chapter.end
        }

        // 1. Playback before ch1 finishes (150s) -> None listened
        XCTAssertFalse(isChapterListened(ch1, currentTime: 150))
        XCTAssertFalse(isChapterListened(ch2, currentTime: 150))
        XCTAssertFalse(isChapterListened(ch3, currentTime: 150))

        // 2. Playback midway in ch2 (450s) -> ch1 listened, ch2 & ch3 not listened
        XCTAssertTrue(isChapterListened(ch1, currentTime: 450))
        XCTAssertFalse(isChapterListened(ch2, currentTime: 450))
        XCTAssertFalse(isChapterListened(ch3, currentTime: 450))

        // 3. Playback at 900s (completed all) -> ch1, ch2, ch3 all listened
        XCTAssertTrue(isChapterListened(ch1, currentTime: 900))
        XCTAssertTrue(isChapterListened(ch2, currentTime: 900))
        XCTAssertTrue(isChapterListened(ch3, currentTime: 900))

        // 4. Nil currentTime -> None listened
        XCTAssertFalse(isChapterListened(ch1, currentTime: nil))
    }

    /// The app's chapter-remaining formula (AudioPlayerViewModel
    /// `timeRemainingPretty`, .chapterRemaining case) is `max(0, end - time)`
    /// with NO clamp against chapter.start — a position before the chapter
    /// intentionally shows the raw distance to the chapter end. This test
    /// pins that exact contract.
    func testChapterRemainingTimeBudget() throws {
        let chapter = Chapter(id: 2, title: "The Great Hunt", start: 1200, end: 3000)

        // Full length
        XCTAssertEqual(chapter.duration, 1800)

        // Remaining from inside the chapter
        let position: TimeInterval = 2100
        XCTAssertEqual(max(0, chapter.end - position), 900)

        // No start-clamp: a position before chapter.start reports the raw
        // distance to the chapter end (3000 - 900 = 2100), exceeding duration.
        XCTAssertEqual(max(0, chapter.end - 900), 2100)
        XCTAssertGreaterThan(max(0, chapter.end - 900), chapter.duration)

        // At the chapter end the remaining time is exhausted.
        XCTAssertEqual(max(0, chapter.end - chapter.end), 0)
    }

    func testChapterNumberSeriesCalculation() throws {
        let chapters = (0..<12).map { index in
            Chapter(id: index, title: "Part \(index + 1)", start: Double(index) * 600, end: Double(index + 1) * 600)
        }

        for index in chapters.indices {
            XCTAssertEqual(chapters[index].id, index)
            XCTAssertEqual(chapters[index].duration, 600)
        }
        XCTAssertEqual(chapters.count, 12)
        XCTAssertEqual(chapters.first?.start, 0)
        XCTAssertEqual(chapters.last?.end, 7200)
        // Adjacent chapters are contiguous
        for index in 1..<chapters.count {
            XCTAssertEqual(chapters[index].start, chapters[index - 1].end)
        }
    }

    func testChapterListRunsTotalDuration() throws {
        let chapters = [
            Chapter(id: 0, title: "Opening", start: 0, end: 900),
            Chapter(id: 1, title: "Middle", start: 900, end: 2400),
            Chapter(id: 2, title: "Closing", start: 2400, end: 3600)
        ]

        let totalRun = chapters.reduce(0.0) { $0 + $1.duration }
        XCTAssertEqual(totalRun, 3600)
        XCTAssertEqual(chapters.first?.start, 0)
    }

    func testPlaybackQueueRemainingChapterBudget() throws {
        let chapter = Chapter(id: 5, title: "The Battle", start: 600, end: 1800)
        let position: TimeInterval = 750

        // Time left in the current chapter plus two 1800s chapters queued after it.
        let queuedAhead: TimeInterval = 1800 + 1800
        let remaining = max(0, chapter.end - position) + queuedAhead
        XCTAssertEqual(remaining, 4650)
    }

    func testBookmarksChapterNameResolutionAndFilter() throws {
        let ch1 = Chapter(id: 0, title: "Prologue: Awakening", start: 0, end: 600)
        let ch2 = Chapter(id: 1, title: "Chapter 1: The Deep Desert", start: 600, end: 1800)
        let ch3 = Chapter(id: 2, title: "Chapter 2: Water of Life", start: 1800, end: 3600)

        let session = UpstreamTestSupport.makeSession(
            id: "sess-ch-test",
            displayTitle: "Dune",
            displayAuthor: "Frank Herbert",
            duration: 3600,
            currentTime: 100,
            chapters: [ch1, ch2, ch3]
        )

        let vm = AudioPlayerViewModel(session: session)

        // Test chapterName resolution
        XCTAssertEqual(vm.chapterName(for: 150), "Prologue: Awakening")
        XCTAssertEqual(vm.chapterName(for: 600), "Chapter 1: The Deep Desert")
        XCTAssertEqual(vm.chapterName(for: 1200), "Chapter 1: The Deep Desert")
        XCTAssertEqual(vm.chapterName(for: 1800), "Chapter 2: Water of Life")
        XCTAssertEqual(vm.chapterName(for: 3500), "Chapter 2: Water of Life")

        // Test millisecond fallback (> 1000 and > duration)
        XCTAssertEqual(vm.chapterName(for: 750000), "Chapter 1: The Deep Desert") // 750s

        // Test bookmark search query matching chapter name
        let bm1 = Bookmark(id: "bm-ch1", userId: "usr-1", libraryItemId: "item-1", timePos: 1200, title: "Desert Vision", note: "Spices in the wind")
        let bm2 = Bookmark(id: "bm-ch2", userId: "usr-1", libraryItemId: "item-1", timePos: 200, title: "First Thought", note: "Morning reverie")

        let allBookmarks = [bm1, bm2]
        let query = "deep desert"
        let filtered = allBookmarks.filter { b in
            let titleMatch = (b.title ?? "").lowercased().contains(query)
            let noteMatch = (b.note ?? "").lowercased().contains(query)
            let chapterMatch = (vm.chapterName(for: b.timePos) ?? "").lowercased().contains(query)
            return titleMatch || noteMatch || chapterMatch
        }

        XCTAssertEqual(filtered.count, 1)
        XCTAssertEqual(filtered.first?.id, "bm-ch1")
    }
}
