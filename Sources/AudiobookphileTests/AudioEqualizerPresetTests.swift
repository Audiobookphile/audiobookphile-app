//
//  AudioEqualizerPresetTests.swift
//  AudiobookphileTests
//

import XCTest
@testable import Audiobookphile

@MainActor
final class AudioEqualizerPresetTests: XCTestCase {

    func testAudioEqualizerPresetsAndDSPMapping() throws {
        var settings = AppState.shared.settings

        // 1. Speech Clarity
        XCTAssertEqual(AudioEqualizerPreset.speechClarity.rawValue, "Speech Clarity")
        XCTAssertEqual(AudioEqualizerPreset.speechClarity.icon, "waveform.and.person.filled")
        settings.spokenAudioModeEnabled = true
        settings.vocalBoostEnabled = true
        settings.deEsserEnabled = true
        settings.lowCutFilterEnabled = true
        settings.volumeLevelerEnabled = false
        AppState.shared.updateSettings(settings)
        AudioPlayerService.shared.applyAudioDSP()

        // 2. Night Mode
        XCTAssertEqual(AudioEqualizerPreset.nightMode.rawValue, "Night Mode")
        XCTAssertEqual(AudioEqualizerPreset.nightMode.icon, "moon.stars.fill")
        settings.volumeLevelerEnabled = true
        AppState.shared.updateSettings(settings)
        AudioPlayerService.shared.applyAudioDSP()
        XCTAssertTrue(AppState.shared.settings.volumeLevelerEnabled)

        // 3. Flat / Bypass
        XCTAssertEqual(AudioEqualizerPreset.audiophileFlat.rawValue, "Flat / Bypass")
        settings.vocalBoostEnabled = false
        settings.deEsserEnabled = false
        settings.lowCutFilterEnabled = false
        settings.volumeLevelerEnabled = false
        AppState.shared.updateSettings(settings)
        AudioPlayerService.shared.applyAudioDSP()
        XCTAssertFalse(AppState.shared.settings.vocalBoostEnabled)
    }
}
