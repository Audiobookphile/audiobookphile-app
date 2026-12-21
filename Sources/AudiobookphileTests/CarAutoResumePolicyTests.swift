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

    // MARK: - Restoring the last played book when nothing is loaded

    /// Car connects after a relaunch: no session loaded, a remembered book
    /// exists, Auto Resume is on -> restore and resume it.
    func testCarRouteRestoresLastPlayedWhenNothingLoaded() {
        XCTAssertTrue(
            CarAutoResumePolicy.shouldRestoreLastSession(
                isCarAudioRoute: true,
                autoResumeEnabled: true,
                hasLoadedSession: false,
                hasLastPlayedItem: true,
                isPlaying: false
            )
        )
    }

    func testRestoreRequiresAutoResume() {
        XCTAssertFalse(
            CarAutoResumePolicy.shouldRestoreLastSession(
                isCarAudioRoute: true,
                autoResumeEnabled: false,
                hasLoadedSession: false,
                hasLastPlayedItem: true,
                isPlaying: false
            )
        )
    }

    /// A loaded session is handled by shouldResume, never by the restore path.
    func testRestoreDoesNotRunWhenSessionLoaded() {
        XCTAssertFalse(
            CarAutoResumePolicy.shouldRestoreLastSession(
                isCarAudioRoute: true,
                autoResumeEnabled: true,
                hasLoadedSession: true,
                hasLastPlayedItem: true,
                isPlaying: false
            )
        )
    }

    func testRestoreRequiresRememberedBook() {
        XCTAssertFalse(
            CarAutoResumePolicy.shouldRestoreLastSession(
                isCarAudioRoute: true,
                autoResumeEnabled: true,
                hasLoadedSession: false,
                hasLastPlayedItem: false,
                isPlaying: false
            )
        )
    }

    func testRestoreNeverRunsForNonCarRoute() {
        XCTAssertFalse(
            CarAutoResumePolicy.shouldRestoreLastSession(
                isCarAudioRoute: false,
                autoResumeEnabled: true,
                hasLoadedSession: false,
                hasLastPlayedItem: true,
                isPlaying: false
            )
        )
    }
}
