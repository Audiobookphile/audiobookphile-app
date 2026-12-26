//
//  AppSettingsQuickJumpTests.swift
//  AudiobookphileTests
//
//  Jump-interval settings shared by the double-tap seek gestures (Feature 111)
//  and the quick-jump duration picker.
//

import XCTest
@testable import Audiobookphile

@MainActor
final class AppSettingsQuickJumpTests: XCTestCase {

    func testQuickJumpDurationSettingsUpdate() throws {
        var settings = AppSettings()
        XCTAssertEqual(settings.jumpForwardTime, 30)
        XCTAssertEqual(settings.jumpBackwardsTime, 10)

        // Update to non-default jump intervals
        settings.jumpForwardTime = 45
        settings.jumpBackwardsTime = 15

        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(AppSettings.self, from: data)

        XCTAssertEqual(decoded.jumpForwardTime, 45)
        XCTAssertEqual(decoded.jumpBackwardsTime, 15)

        // Verify supported intervals
        let supported = [5, 10, 15, 30, 45, 60]
        for interval in supported {
            settings.jumpForwardTime = interval
            settings.jumpBackwardsTime = interval
            XCTAssertEqual(settings.jumpForwardTime, interval)
            XCTAssertEqual(settings.jumpBackwardsTime, interval)
        }
    }

    func testDoubleTapSeekIntervals() throws {
        let settings = AppSettings()
        XCTAssertEqual(settings.jumpBackwardsTime, 10)
        XCTAssertEqual(settings.jumpForwardTime, 30)

        let rewindLabel = "-\(settings.jumpBackwardsTime)s"
        let forwardLabel = "+\(settings.jumpForwardTime)s"

        XCTAssertEqual(rewindLabel, "-10s")
        XCTAssertEqual(forwardLabel, "+30s")
    }
}
