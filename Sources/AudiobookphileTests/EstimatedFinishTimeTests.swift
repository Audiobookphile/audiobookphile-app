//
//  EstimatedFinishTimeTests.swift
//  AudiobookphileTests
//
//  Feature 107: three-way time-remaining toggle (total remaining, chapter
//  remaining, estimated finish clock time).
//

import XCTest
@testable import Audiobookphile

@MainActor
final class EstimatedFinishTimeTests: XCTestCase {

    func testEstimatedCompletionClockTimeAndThreeWayToggle() throws {
        let session = UpstreamTestSupport.makeSession(
            id: "sess-finish-test",
            displayTitle: "Test Book",
            displayAuthor: "Test Author",
            duration: 3600,
            currentTime: 600,
            playbackRate: 1.5,
            chapters: [
                Chapter(id: 0, title: "Chapter 1", start: 0, end: 1800),
                Chapter(id: 1, title: "Chapter 2", start: 1800, end: 3600)
            ]
        )

        let vm = AudioPlayerViewModel(session: session)
        AudioPlayerService.shared.setPlaybackRate(1.5)
        defer { AudioPlayerService.shared.setPlaybackRate(1.0) }

        // Initial mode: total remaining
        XCTAssertEqual(vm.timeRemainingMode, .totalRemaining)
        // Duration 3600, currentTime 600 -> raw remaining 3000. At 1.5x -> 2000s = 33m 20s
        let formattedTotal = vm.formattedRemainingTime(for: 600)
        XCTAssertEqual(formattedTotal, "-33:20")

        // Toggle 1: chapter remaining (Chapter 1 end is 1800, remaining 1200 / 1.5 = 800s = 13m 20s)
        vm.toggleTimeRemainingMode()
        XCTAssertEqual(vm.timeRemainingMode, .chapterRemaining)
        let formattedChapter = vm.formattedRemainingTime(for: 600)
        XCTAssertEqual(formattedChapter, "-13:20")

        // Toggle 2: estimated finish clock time
        vm.toggleTimeRemainingMode()
        XCTAssertEqual(vm.timeRemainingMode, .estimatedFinishTime)

        // Mock base date: 2:00:00 PM
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let baseDate = Date(timeIntervalSince1970: 1700000000)
        let finishFormatted = vm.formattedRemainingTime(for: 600, from: baseDate)
        XCTAssertTrue(finishFormatted.starts(with: "Ends "))

        // Toggle 3: cycles back to totalRemaining
        vm.toggleTimeRemainingMode()
        XCTAssertEqual(vm.timeRemainingMode, .totalRemaining)
    }
}
