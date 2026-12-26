//
//  SleepTimerChimeSettingsCodableTests.swift
//  AudiobookphileTests
//
//  Chime/OLED-dim fields originate from Feature 42; the timer behavior lives
//  in SleepTimerTests, this file keeps the settings-vocabulary fact.
//

import XCTest
@testable import Audiobookphile

@MainActor
final class SleepTimerChimeSettingsCodableTests: XCTestCase {

    func testSleepTimerChimeAndDimSettingsCodable() throws {
        let json = Data("""
        {"sleepTimerChimeEnabled": false, "sleepTimerDimScreenEnabled": true}
        """.utf8)
        let settings = try JSONDecoder().decode(AppSettings.self, from: json)
        XCTAssertFalse(settings.sleepTimerChimeEnabled)
        XCTAssertTrue(settings.sleepTimerDimScreenEnabled)

        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(AppSettings.self, from: data)
        XCTAssertFalse(decoded.sleepTimerChimeEnabled)
        XCTAssertTrue(decoded.sleepTimerDimScreenEnabled)
    }
}
