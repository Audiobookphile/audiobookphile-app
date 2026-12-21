import XCTest
@testable import Audiobookphile

/// Exhaustive truth table for the rule that makes the app resume its loaded
/// audiobook when the phone connects to a car's Bluetooth/CarPlay route,
/// instead of iOS auto-resuming the Music app.
final class CarAutoResumePolicyTests: XCTestCase {

    /// The desired car case: a car route appears, a book is loaded and paused,
    /// and Auto Resume is on.
    func testCarRouteWithLoadedPausedBookResumes() {
        XCTAssertTrue(
            CarAutoResumePolicy.shouldResume(
                isCarAudioRoute: true,
                autoResumeEnabled: true,
                hasLoadedSession: true,
                isPlaying: false
            )
        )
    }

    /// The user turned "Auto Resume" off: entering the car must not start audio.
    func testDisabledSettingNeverResumes() {
        XCTAssertFalse(
            CarAutoResumePolicy.shouldResume(
                isCarAudioRoute: true,
                autoResumeEnabled: false,
                hasLoadedSession: true,
                isPlaying: false
            )
        )
    }

    /// Nothing is loaded in the player — there is no book to play.
    func testNoLoadedSessionDoesNotResume() {
        XCTAssertFalse(
            CarAutoResumePolicy.shouldResume(
                isCarAudioRoute: true,
                autoResumeEnabled: true,
                hasLoadedSession: false,
                isPlaying: false
            )
        )
    }

    /// Already playing: the route change must not restart or double-start it.
    func testAlreadyPlayingIsLeftAlone() {
        XCTAssertFalse(
            CarAutoResumePolicy.shouldResume(
                isCarAudioRoute: true,
                autoResumeEnabled: true,
                hasLoadedSession: true,
                isPlaying: true
            )
        )
    }

    /// Connecting headphones/AirPods in the pocket is not a car connect.
    func testNonCarRouteDoesNotResume() {
        XCTAssertFalse(
            CarAutoResumePolicy.shouldResume(
                isCarAudioRoute: false,
                autoResumeEnabled: true,
                hasLoadedSession: true,
                isPlaying: false
            )
        )
    }
}
