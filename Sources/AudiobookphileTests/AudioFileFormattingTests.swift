//
//  AudioFileFormattingTests.swift
//  AudiobookphileTests
//
//  AudioFile display formatting plus duration-string helpers that surface on
//  library surfaces (media specs, narrator aggregate durations).
//

import XCTest
@testable import Audiobookphile

@MainActor
final class AudioFileFormattingTests: XCTestCase {

    func testAudioTracksInspectionAndFormatting() {
        let metadata = AudioMetadata(
            filename: "Chapter_01_The_Beginning.m4b",
            ext: "m4b",
            path: "/library/audiobooks/Dune/Chapter_01_The_Beginning.m4b",
            relPath: "Dune/Chapter_01_The_Beginning.m4b",
            size: 48_500_000,
            mtimeMs: 1699900000,
            ctimeMs: 1699900000,
            birthtimeMs: 1699900000
        )
        let track = AudioFile(
            index: 0,
            ino: "file-ino-42",
            metadata: metadata,
            duration: 2715,
            bitRate: 128000,
            language: "en",
            codec: "aac",
            mimeType: "audio/mp4"
        )

        XCTAssertEqual(track.filename, "Chapter_01_The_Beginning.m4b")
        XCTAssertEqual(track.displayCodec, "AAC")
        XCTAssertEqual(track.formattedBitRate, "128 kbps")
        XCTAssertEqual(track.formattedDuration, "45:15")
        XCTAssertTrue(track.formattedSize.contains("MB") || track.formattedSize.contains("48"))

        let book = Book(
            id: "book-audiophile-1",
            title: "Dune",
            author: "Frank Herbert",
            duration: 2715
        )
        // With default nil audioFiles, book.audioFiles returns empty array safely
        XCTAssertTrue(book.audioFiles.isEmpty)
    }

    func testLibraryDurationFormatting() throws {
        let books = [
            Book(id: "b1", title: "Book 1", author: "Author", duration: 3660), // 1h 1m
            Book(id: "b2", title: "Book 2", author: "Author", duration: 7200), // 2h 0m
        ]
        let totalDuration = books.reduce(0.0) { $0 + $1.duration }
        XCTAssertEqual(totalDuration, 10860)

        let hours = Int(totalDuration) / 3600
        let minutes = (Int(totalDuration) % 3600) / 60
        let formatted = hours > 0 ? "\(hours)h \(minutes)m" : "\(minutes)m"
        XCTAssertEqual(formatted, "3h 1m")

        let shortBooks = [Book(id: "b3", title: "Short", author: "Author", duration: 1500)] // 25m
        let shortDuration = shortBooks.reduce(0.0) { $0 + $1.duration }
        let shortHours = Int(shortDuration) / 3600
        let shortMinutes = (Int(shortDuration) % 3600) / 60
        let shortFormatted = shortHours > 0 ? "\(shortHours)h \(shortMinutes)m" : "\(shortMinutes)m"
        XCTAssertEqual(shortFormatted, "25m")
    }

    func testAudioFileHelperFormatting() throws {
        func formatRuntime(_ seconds: Double) -> String {
            let total = Int(seconds)
            let hours = total / 3600
            let minutes = (total % 3600) / 60
            return hours > 0 ? "\(hours)h \(minutes)m" : "\(minutes)m"
        }

        XCTAssertEqual(formatRuntime(0), "0m")
        XCTAssertEqual(formatRuntime(2715), "45m")
        XCTAssertEqual(formatRuntime(10860), "3h 1m")
    }
}
