//
//  ShakeToResetSettingTests.swift
//  AudiobookphileTests
//

import XCTest
@testable import Audiobookphile

@MainActor
final class ShakeToResetSettingTests: XCTestCase {

    func testShakeToResetSleepTimerSetting() throws {
        var settings = AppSettings()
        XCTAssertTrue(settings.shakeToResetSleepTimer)

        settings.shakeToResetSleepTimer = false
        XCTAssertFalse(settings.shakeToResetSleepTimer)
    }
}
