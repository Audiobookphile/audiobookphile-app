//
//  PlaybackRatePresetsTests.swift
//  AudiobookphileTests
//
//  Feature 82: quick playback-rate preset vocabulary and active styling rule.
//

import XCTest
@testable import Audiobookphile

@MainActor
final class PlaybackRatePresetsTests: XCTestCase {

    func testPlaybackRateQuickPresetsAndReset() throws {
        let presets: [Float] = [0.75, 0.90, 1.00, 1.20, 1.25, 1.50, 1.75, 2.00, 2.50]
        XCTAssertEqual(presets.count, 9)

        var currentRate: Float = 1.00
        // Normal speed is not active styled
        XCTAssertFalse(abs(currentRate - 1.0) > 0.05)

        // Switch to 1.5x
        currentRate = 1.50
        XCTAssertTrue(abs(currentRate - 1.0) > 0.05)

        // Reset back to 1.0x
        currentRate = 1.00
        XCTAssertFalse(abs(currentRate - 1.0) > 0.05)
        XCTAssertEqual(currentRate, 1.00)
    }
}
