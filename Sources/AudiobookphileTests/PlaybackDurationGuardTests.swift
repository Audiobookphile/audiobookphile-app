import XCTest
@testable import Audiobookphile

final class PlaybackDurationGuardTests: XCTestCase {

    func testRejectsCorruptedLocalFileDuration() {
        // Sapiens 15.3h session vs 786.5s misfiled Dark Psychology chapter.
        XCTAssertNil(PlaybackDurationGuard.acceptedObservedDuration(
            serverDuration: 55090,
            observedDuration: 786.5
        ))
    }

    func testRejectsInflatedDuration() {
        XCTAssertNil(PlaybackDurationGuard.acceptedObservedDuration(
            serverDuration: 786.5,
            observedDuration: 55090
        ))
    }

    func testAcceptsSmallContainerDrift() {
        XCTAssertEqual(PlaybackDurationGuard.acceptedObservedDuration(
            serverDuration: 55090,
            observedDuration: 55094.5
        ), 55094.5)
    }

    func testIgnoresRoundingNoise() {
        XCTAssertNil(PlaybackDurationGuard.acceptedObservedDuration(
            serverDuration: 55090,
            observedDuration: 55091.5
        ))
    }

    func testRefinesUnknownServerDuration() {
        XCTAssertEqual(PlaybackDurationGuard.acceptedObservedDuration(
            serverDuration: 0,
            observedDuration: 786.5
        ), 786.5)
    }

    func testRejectsNonFiniteOrZero() {
        XCTAssertNil(PlaybackDurationGuard.acceptedObservedDuration(
            serverDuration: 55090,
            observedDuration: 0
        ))
        XCTAssertNil(PlaybackDurationGuard.acceptedObservedDuration(
            serverDuration: 55090,
            observedDuration: .nan
        ))
    }
}
