//
//  AppSettingsHapticsToggleTests.swift
//  AudiobookphileTests
//

import XCTest
@testable import Audiobookphile

@MainActor
final class AppSettingsHapticsToggleTests: XCTestCase {

    func testHapticsDefaultIsOn() throws {
        var settings = AppSettings()
        XCTAssertTrue(settings.hapticsEnabled)

        settings.hapticsEnabled = false
        XCTAssertFalse(settings.hapticsEnabled)
    }
}
