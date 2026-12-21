import Foundation

/// Decides whether connecting to a car audio route should resume the book.
///
/// When an iPhone connects to a car over Bluetooth, iOS auto-resumes the last
/// media app — usually Apple Music — unless another app claims playback. The
/// route observer in `AudioPlayerEngine` sees the `.newDeviceAvailable` route
/// change and this policy decides whether to start the loaded audiobook, so
/// getting into the car plays the book instead of the Music app.
///
/// The observer cannot be tested without a live AVAudioSession, so the rule is
/// kept here as a pure function — the same pattern as `PlaybackTransportState`
/// — and can be asserted directly.
enum CarAutoResumePolicy {

    /// - Parameters:
    ///   - isCarAudioRoute: the new route is a Bluetooth or CarPlay output.
    ///   - autoResumeEnabled: the user's "Auto Resume" setting.
    ///   - hasLoadedSession: an audiobook is loaded in the player (paused or not).
    ///   - isPlaying: playback is already running — nothing to resume.
    /// - Returns: true when the route connect should start playback.
    static func shouldResume(
        isCarAudioRoute: Bool,
        autoResumeEnabled: Bool,
        hasLoadedSession: Bool,
        isPlaying: Bool
    ) -> Bool {
        guard isCarAudioRoute else { return false }
        guard autoResumeEnabled else { return false }
        guard hasLoadedSession else { return false }
        return !isPlaying
    }
}
