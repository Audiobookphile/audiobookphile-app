//
//  PlaybackSpeedFineAdjustmentTests.swift
//  AudiobookphileTests
//

import XCTest
@testable import Audiobookphile

@MainActor
final class PlaybackSpeedFineAdjustmentTests: XCTestCase {

    func testPlaybackSpeedFineAdjustment() throws {
        let playerService = AudioPlayerService.shared
        playerService.setPlaybackRate(1.25)
        XCTAssertEqual(playerService.playbackRate, 1.25, accuracy: 0.01)

        playerService.setPlaybackRate(0.85)
        XCTAssertEqual(playerService.playbackRate, 0.85, accuracy: 0.01)

        playerService.setPlaybackRate(1.0)
        XCTAssertEqual(playerService.playbackRate, 1.0, accuracy: 0.01)

        var settings = AppSettings()
        settings.perBookPlaybackSpeedEnabled = true
        XCTAssertTrue(settings.perBookPlaybackSpeedEnabled)
    }
}
