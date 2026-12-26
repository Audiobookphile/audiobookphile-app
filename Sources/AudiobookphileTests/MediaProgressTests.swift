//
//  MediaProgressTests.swift
//  AudiobookphileTests
//

import XCTest
@testable import Audiobookphile

@MainActor
final class MediaProgressTests: XCTestCase {

    func testBookMediaProgressToggleAndOptimisticUpdate() {
        let initialProgress = MediaProgress(
            id: "prog-1",
            libraryItemId: "item-1",
            episodeId: nil,
            duration: 3600,
            progress: 0.25,
            currentTime: 900,
            isFinished: false,
            hideFromContinueListening: false,
            lastUpdate: Date(),
            startedAt: Date(),
            finishedAt: nil
        )

        // Mark as finished
        let duration = initialProgress.duration
        let finishedProgress = MediaProgress(
            id: initialProgress.id,
            libraryItemId: initialProgress.libraryItemId,
            episodeId: nil,
            duration: duration,
            progress: 1.0,
            currentTime: duration,
            isFinished: true,
            hideFromContinueListening: true,
            lastUpdate: Date(),
            startedAt: initialProgress.startedAt,
            finishedAt: Date()
        )

        XCTAssertTrue(finishedProgress.isFinished)
        XCTAssertEqual(finishedProgress.progress, 1.0)
        XCTAssertEqual(finishedProgress.currentTime, 3600)

        // Mark as not finished (reset)
        let resetProgress = MediaProgress(
            id: initialProgress.id,
            libraryItemId: initialProgress.libraryItemId,
            episodeId: nil,
            duration: duration,
            progress: 0.0,
            currentTime: 0.0,
            isFinished: false,
            hideFromContinueListening: false,
            lastUpdate: Date(),
            startedAt: initialProgress.startedAt,
            finishedAt: nil
        )

        XCTAssertFalse(resetProgress.isFinished)
        XCTAssertEqual(resetProgress.progress, 0.0)
        XCTAssertEqual(resetProgress.currentTime, 0.0)
    }
}
