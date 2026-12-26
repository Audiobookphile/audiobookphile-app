//
//  HapticsToggleTests.swift
//  AudiobookphileTests
//
//  Feature 95: haptics master toggle and the DesignTokens.Haptics switch.
//

import XCTest
@testable import Audiobookphile

@MainActor
final class HapticsToggleTests: XCTestCase {

    func testHapticsGlobalToggleSetting() throws {
        var settings = AppSettings()
        XCTAssertTrue(settings.hapticsEnabled)

        settings.hapticsEnabled = false
        XCTAssertFalse(settings.hapticsEnabled)

        DesignTokens.Haptics.isEnabled = false
        XCTAssertFalse(DesignTokens.Haptics.isEnabled)
        // Calling haptic methods should execute silently without crashing
        DesignTokens.Haptics.selection()
        DesignTokens.Haptics.light()
        DesignTokens.Haptics.medium()
        DesignTokens.Haptics.success()
        DesignTokens.Haptics.warning()

        DesignTokens.Haptics.isEnabled = true
        XCTAssertTrue(DesignTokens.Haptics.isEnabled)
    }
}
