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
}
