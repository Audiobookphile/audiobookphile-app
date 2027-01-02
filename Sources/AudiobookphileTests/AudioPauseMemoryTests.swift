//
//  AudioPauseMemoryTests.swift
//  AudiobookphileTests
//
//  Pausing remembers the moment across launches so resuming a long time later
//  still applies the smart rewind.
//

import XCTest
@testable import Audiobookphile

@MainActor
final class AudioPauseMemoryTests: XCTestCase {

    override func tearDown() {
        UserDefaults.standard.removeObject(forKey: AudioPlayerService.lastPausedAtKey)
        LastPlayedSnapshot.clear()
        super.tearDown()
    }

    func testPauseTimestampRoundTripsThroughUserDefaults() {
        let service = AudioPlayerService.shared
        let pausedAt = Date(timeIntervalSince1970: 1_700_000_000)

        service.persistPauseTimestamp(pausedAt)

        let restored = service.persistedPauseTimestamp()
        XCTAssertEqual(restored?.timeIntervalSince1970 ?? 0, 1_700_000_000, accuracy: 0.001)
    }

    func testClearingThePauseTimestampRemovesIt() {
        let service = AudioPlayerService.shared
        service.persistPauseTimestamp(Date())
        service.persistPauseTimestamp(nil)

        XCTAssertNil(service.persistedPauseTimestamp())
    }

    func testNoPauseRecordedReturnsNil() {
        UserDefaults.standard.removeObject(forKey: AudioPlayerService.lastPausedAtKey)
        XCTAssertNil(AudioPlayerService.shared.persistedPauseTimestamp())
    }

    func testLastPlayedSnapshotRoundTripsThroughUserDefaults() {
        let pausedAt = Date(timeIntervalSince1970: 1_750_000_000)
        let snapshot = LastPlayedSnapshot(
            libraryItemId: "book-123",
            episodeId: "ep-4",
            title: "The Time Machine",
            author: "H. G. Wells",
            currentTime: 432.5,
            duration: 12_000.0,
            playbackRate: 1.25,
            pausedAt: pausedAt
        )

        LastPlayedSnapshot.save(snapshot)

        let restored = LastPlayedSnapshot.load()
        XCTAssertEqual(restored, snapshot)
    }

    func testClearingLastPlayedSnapshotRemovesIt() {
        let snapshot = LastPlayedSnapshot(
            libraryItemId: "book-456",
            episodeId: nil,
            title: "Frankenstein",
            author: "Mary Shelley",
            currentTime: 90.0,
            duration: 28_000.0,
            playbackRate: 1.0,
            pausedAt: Date()
        )
        LastPlayedSnapshot.save(snapshot)
        LastPlayedSnapshot.clear()

        XCTAssertNil(LastPlayedSnapshot.load())
    }
}
