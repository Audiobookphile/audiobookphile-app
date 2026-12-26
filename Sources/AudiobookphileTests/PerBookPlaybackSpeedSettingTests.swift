//
//  PerBookPlaybackSpeedSettingTests.swift
//  AudiobookphileTests
//

import XCTest
@testable import Audiobookphile

@MainActor
final class PerBookPlaybackSpeedSettingTests: XCTestCase {

    func testPerBookPlaybackSpeedSetting() throws {
        var settings = AppSettings()
        XCTAssertTrue(settings.perBookPlaybackSpeedEnabled)

        settings.perBookPlaybackSpeedEnabled = false
        XCTAssertFalse(settings.perBookPlaybackSpeedEnabled)
    }
}
