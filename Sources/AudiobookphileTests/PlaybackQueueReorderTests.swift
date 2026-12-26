//
//  PlaybackQueueReorderTests.swift
//  AudiobookphileTests
//

import XCTest
@testable import Audiobookphile

@MainActor
final class PlaybackQueueReorderTests: XCTestCase {

    func testPlayNextInPlaybackQueueAndReorder() {
        let playerService = AudioPlayerService.shared
        playerService.clearPlaybackQueue()

        let session1 = UpstreamTestSupport.makeSession(
            id: "session-1",
            displayTitle: "Book One",
            duration: 3600
        )

        let session2 = UpstreamTestSupport.makeSession(
            id: "session-2",
            displayTitle: "Book Two",
            duration: 7200
        )

        let sessionNext = UpstreamTestSupport.makeSession(
            id: "session-next",
            displayTitle: "Book Next",
            duration: 1800
        )

        // Queue session1 and session2
        playerService.addToPlaybackQueue(session: session1)
        playerService.addToPlaybackQueue(session: session2)
        XCTAssertEqual(playerService.playbackQueue.count, 2)

        // Insert sessionNext with playNext
        playerService.playNextInPlaybackQueue(session: sessionNext)
        XCTAssertEqual(playerService.playbackQueue.count, 3)
        XCTAssertEqual(playerService.playbackQueue[0].id, "session-next")
        XCTAssertEqual(playerService.playbackQueue[1].id, "session-1")
        XCTAssertEqual(playerService.playbackQueue[2].id, "session-2")

        // Call playNext with session2 (which is already at index 2) - should move to index 0 without duplicating
        playerService.playNextInPlaybackQueue(session: session2)
        XCTAssertEqual(playerService.playbackQueue.count, 3)
        XCTAssertEqual(playerService.playbackQueue[0].id, "session-2")
        XCTAssertEqual(playerService.playbackQueue[1].id, "session-next")
        XCTAssertEqual(playerService.playbackQueue[2].id, "session-1")

        // Reorder: move item from index 0 to index 2
        playerService.movePlaybackQueueItem(fromIndex: 0, toIndex: 2)
        XCTAssertEqual(playerService.playbackQueue[0].id, "session-next")
        XCTAssertEqual(playerService.playbackQueue[1].id, "session-1")
        XCTAssertEqual(playerService.playbackQueue[2].id, "session-2")

        // Total queue duration
        XCTAssertEqual(playerService.totalQueueDuration, 12600) // 1800 + 3600 + 7200

        playerService.clearPlaybackQueue()
    }
}
