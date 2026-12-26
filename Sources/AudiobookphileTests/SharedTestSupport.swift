//
//  SharedTestSupport.swift
//  AudiobookphileTests
//
//  Cross-suite fixtures shared by the per-module XCTest files that used to
//  live in UpstreamFeaturesTests.swift. Kept deliberately small: only the
//  constructors that more than one suite needed.
//

import Foundation
@testable import Audiobookphile

@MainActor
enum UpstreamTestSupport {

    /// Builds a `PlaybackSession` with audiobook defaults; every parameter
    /// matches the field value the original inline constructors used.
    static func makeSession(
        id: String,
        displayTitle: String,
        displayAuthor: String = "Author",
        duration: TimeInterval,
        currentTime: TimeInterval = 0,
        playbackRate: Float = 1.0,
        chapters: [Chapter] = [],
        manifestUrl: String? = nil
    ) -> PlaybackSession {
        PlaybackSession(
            id: id,
            userId: "user-1",
            libraryId: "lib-1",
            libraryItemId: "item-1",
            episodeId: nil,
            displayTitle: displayTitle,
            displayAuthor: displayAuthor,
            coverPath: nil,
            duration: duration,
            playMethod: 0,
            mediaPlayer: "AVQueuePlayer",
            mediaType: "book",
            audioTracks: [],
            chapters: chapters,
            manifestUrl: manifestUrl,
            missingTrackCount: 0,
            currentTime: currentTime,
            playbackRate: playbackRate,
            startedAt: Date(),
            updatedAt: Date()
        )
    }

    /// Builds a `PlaybackSessionRow` for stats/streak fixtures.
    static func makeRow(
        id: String,
        displayTitle: String,
        displayAuthor: String = "Author",
        timeListening: Double,
        sessionDate: String,
        updatedAt: Date
    ) -> PlaybackSessionRow {
        PlaybackSessionRow(
            id: id,
            displayTitle: displayTitle,
            displayAuthor: displayAuthor,
            timeListening: timeListening,
            sessionDate: sessionDate,
            updatedAt: updatedAt
        )
    }
}

/// Small async counter used to assert that a cache coalesces repeated fetches
/// (originated as the private helper inside UpstreamFeaturesTests.swift).
@MainActor
final class ShelfFetchCounter {
    private var count = 0
    func increment() { count += 1 }
    var value: Int { count }
}
