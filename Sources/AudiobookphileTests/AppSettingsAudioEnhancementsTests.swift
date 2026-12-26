//
//  AppSettingsAudioEnhancementsTests.swift
//  AudiobookphileTests
//

import XCTest
@testable import Audiobookphile

@MainActor
final class AppSettingsAudioEnhancementsTests: XCTestCase {

    func testVolumeBoostSettingsAndDSP() throws {
        var settings = AppSettings()
        XCTAssertEqual(settings.volumeBoost, 1.0)

        settings.volumeBoost = 1.5
        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(AppSettings.self, from: data)
        XCTAssertEqual(decoded.volumeBoost, 1.5)

        // Test boundary values
        settings.volumeBoost = 2.0
        XCTAssertEqual(settings.volumeBoost, 2.0)
    }
}
