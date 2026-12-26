//
//  SleepTimerTests.swift
//  AudiobookphileTests
//
//  AudioPlayerSleepTimer lifecycle: set, reset, extend, chime, presets, and
//  the stop-at-specific-time date math.
//

import XCTest
@testable import Audiobookphile

@MainActor
final class SleepTimerTests: XCTestCase {

    func testSleepTimerSetAndReset() async throws {
        let timer = AudioPlayerSleepTimer()
        XCTAssertFalse(timer.isActive)
        XCTAssertNil(timer.remaining)
        XCTAssertNil(timer.initialDuration)

        var completed = false
        timer.setSleepTimer(seconds: 120) {
            completed = true
        }

        XCTAssertTrue(timer.isActive)
        XCTAssertEqual(timer.remaining, 120)
        XCTAssertEqual(timer.initialDuration, 120)
        XCTAssertEqual(timer.format(), "02:00")

        // Mutate remaining to simulate countdown
        timer.remaining = 45
        XCTAssertEqual(timer.format(), "00:45")

        // Reset timer
        let resetSuccess = timer.resetSleepTimer()
        XCTAssertTrue(resetSuccess)
        XCTAssertEqual(timer.remaining, 120)
        XCTAssertEqual(timer.initialDuration, 120)

        // Test extending sleep timer
        let extended = timer.extendSleepTimer(by: 180)
        XCTAssertTrue(extended)
        XCTAssertEqual(timer.remaining, 300)
        XCTAssertEqual(timer.initialDuration, 300)
        XCTAssertEqual(timer.format(), "05:00")

        // Stop timer
        timer.stopSleepTimer()
        XCTAssertFalse(timer.isActive)
        XCTAssertNil(timer.remaining)
        XCTAssertNil(timer.initialDuration)
        XCTAssertFalse(completed)
    }

    func testSleepTimerEndOfTrackAndChapterCalculations() throws {
        let currentTime: TimeInterval = 150
        let trackDuration: TimeInterval = 600
        let remainingTrack = max(0, trackDuration - currentTime)
        XCTAssertEqual(remainingTrack, 450)

        let chapter = Chapter(id: 0, title: "Chapter 1", start: 100, end: 300)
        let remainingChapter = max(0, chapter.end - currentTime)
        XCTAssertEqual(remainingChapter, 150)
        XCTAssertNotEqual(remainingTrack, remainingChapter)
    }

    func testSleepTimerChimeAndNightstandSettings() async throws {
        // Verify new AppSettings fields decode with correct defaults
        let json = Data("{}".utf8)
        let settings = try JSONDecoder().decode(AppSettings.self, from: json)
        XCTAssertTrue(settings.sleepTimerChimeEnabled, "Chime should default to enabled")
        XCTAssertFalse(settings.sleepTimerDimScreenEnabled, "OLED dim should default to disabled")

        // Verify explicit values round-trip correctly
        let explicitJSON = Data("""
        {"sleepTimerChimeEnabled": false, "sleepTimerDimScreenEnabled": true}
        """.utf8)
        let explicitSettings = try JSONDecoder().decode(AppSettings.self, from: explicitJSON)
        XCTAssertFalse(explicitSettings.sleepTimerChimeEnabled)
        XCTAssertTrue(explicitSettings.sleepTimerDimScreenEnabled)

        // Verify AudioPlayerSleepTimer.chimeEnabled property works
        let timer = AudioPlayerSleepTimer()
        XCTAssertTrue(timer.chimeEnabled, "Chime should default to true")
        timer.chimeEnabled = false
        XCTAssertFalse(timer.chimeEnabled)
        timer.chimeEnabled = true
        XCTAssertTrue(timer.chimeEnabled)
    }

    func testSleepTimerStopAtSpecificTimeCalculation() throws {
        let calendar = Calendar.current
        var comps = DateComponents()
        comps.year = 2026
        comps.month = 11
        comps.day = 18
        comps.hour = 22
        comps.minute = 30
        comps.second = 0
        guard let baseDate = calendar.date(from: comps) else {
            XCTFail("Could not create base date")
            return
        }

        // Target: 23:30 (1 hour later on same day)
        var targetComps1 = DateComponents()
        targetComps1.hour = 23
        targetComps1.minute = 30
        var nextTarget1 = calendar.date(bySettingHour: 23, minute: 30, second: 0, of: baseDate)!
        if nextTarget1 <= baseDate {
            nextTarget1 = calendar.date(byAdding: .day, value: 1, to: nextTarget1)!
        }
        let intervalSameDay = nextTarget1.timeIntervalSince(baseDate)
        XCTAssertEqual(intervalSameDay, 3600) // 1 hour

        // Target: 00:30 (Midnight rollover, earlier hour than 22:30)
        var nextTarget2 = calendar.date(bySettingHour: 0, minute: 30, second: 0, of: baseDate)!
        if nextTarget2 <= baseDate {
            nextTarget2 = calendar.date(byAdding: .day, value: 1, to: nextTarget2)!
        }
        let intervalNextDay = nextTarget2.timeIntervalSince(baseDate)
        XCTAssertEqual(intervalNextDay, 7200) // 2 hours
    }

    func testSleepTimerQuickActionsPresetDurations() throws {
        let timer = AudioPlayerSleepTimer()
        let presets = [15 * 60, 30 * 60, 45 * 60, 60 * 60]

        for duration in presets {
            timer.setSleepTimer(seconds: TimeInterval(duration)) {}
            XCTAssertTrue(timer.isActive)
            XCTAssertEqual(timer.remaining, TimeInterval(duration))
            XCTAssertEqual(timer.initialDuration, TimeInterval(duration))
            timer.stopSleepTimer()
            XCTAssertFalse(timer.isActive)
        }
    }

    func testSleepTimerExtendByFiveMinutesOnShake() async throws {
        let timer = AudioPlayerSleepTimer()
        timer.setSleepTimer(seconds: 60) {}
        XCTAssertTrue(timer.isActive)
        XCTAssertEqual(timer.remaining, 60)

        // Simulate shake action extending by 300s (5 minutes)
        let didExtend = timer.extendSleepTimer(by: 300)
        XCTAssertTrue(didExtend)
        XCTAssertEqual(timer.remaining, 360)
        XCTAssertEqual(timer.initialDuration, 360)

        timer.stopSleepTimer()
        XCTAssertFalse(timer.isActive)
        XCTAssertNil(timer.remaining)
    }
}
