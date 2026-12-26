//
//  PlaybackQueueTests.swift
//  AudiobookphileTests
//

import XCTest
@testable import Audiobookphile

@MainActor
final class PlaybackQueueTests: XCTestCase {

    func testPlaybackQueueManagement() throws {
        let playerService = AudioPlayerService.shared
        playerService.clearPlaybackQueue()
        XCTAssertTrue(playerService.playbackQueue.isEmpty)

        let session1 = UpstreamTestSupport.makeSession(
            id: "q-1",
            displayTitle: "Book One",
            displayAuthor: "Author One",
            duration: 1000
        )

        let session2 = UpstreamTestSupport.makeSession(
            id: "q-2",
            displayTitle: "Book Two",
            displayAuthor: "Author Two",
            duration: 2000
        )

        playerService.addToPlaybackQueue(session: session1)
        playerService.addToPlaybackQueue(session: session2)
        XCTAssertEqual(playerService.playbackQueue.count, 2)
        XCTAssertEqual(playerService.playbackQueue[0].displayTitle, "Book One")
        XCTAssertEqual(playerService.playbackQueue[1].displayTitle, "Book Two")

        playerService.removeFromPlaybackQueue(at: 0)
        XCTAssertEqual(playerService.playbackQueue.count, 1)
        XCTAssertEqual(playerService.playbackQueue[0].displayTitle, "Book Two")

        playerService.clearPlaybackQueue()
        XCTAssertTrue(playerService.playbackQueue.isEmpty)
    }
}
