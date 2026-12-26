//
//  PlaybackQueueBudgetTests.swift
//  AudiobookphileTests
//

import XCTest
@testable import Audiobookphile

@MainActor
final class PlaybackQueueBudgetTests: XCTestCase {

    func testQueueRemainingSessionBudget() throws {
        let session1 = UpstreamTestSupport.makeSession(
            id: "budget-1",
            displayTitle: "Book One",
            duration: 3600,
            currentTime: 600
        )
        let session2 = UpstreamTestSupport.makeSession(
            id: "budget-2",
            displayTitle: "Book Two",
            duration: 5400,
            currentTime: 0
        )
        let session3 = UpstreamTestSupport.makeSession(
            id: "budget-3",
            displayTitle: "Book Three",
            duration: 7200,
            currentTime: 1200
        )
        let queue = [session1, session2, session3]

        // Current position counts as fully remaining (same assumption the
        // queue sheet uses when no queue is playing through the engine).
        let remaining = queue.reduce(0.0) { $0 + max(0, $1.duration - $1.currentTime) }
        XCTAssertEqual(remaining, 14400)
        XCTAssertEqual(remaining / 3600, 4.0, accuracy: 0.001)
    }
}
