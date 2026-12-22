import Foundation

/// Guards the session's known runtime against a wildly different duration
/// reported by the player item.
///
/// The Sapiens incident: a corrupted local download (a 786.5s Dark Psychology
/// chapter filed under Sapiens track_0) made AVPlayer report a 786.5s duration.
/// `handlePeriodicTimeUpdate` trusted that value and rewrote the 15.3h session
/// duration, which the client then synced to the server as the book's runtime.
/// A player-observed duration may refine unknowns or small drift, but it must
/// never override a known server duration by more than 3x in either direction.
enum PlaybackDurationGuard {

    /// Returns the observed duration to adopt, or nil when it should be rejected.
    /// An absolute difference of <= 2s is ordinary container rounding and is
    /// also reported as nil (no update needed).
    static func acceptedObservedDuration(
        serverDuration: TimeInterval,
        observedDuration: TimeInterval
    ) -> TimeInterval? {
        guard observedDuration.isFinite, observedDuration > 0 else { return nil }
        guard serverDuration.isFinite, serverDuration > 0 else { return observedDuration }
        if abs(observedDuration - serverDuration) <= 2 { return nil }
        if observedDuration > serverDuration * 3 || observedDuration < serverDuration / 3 {
            return nil
        }
        return observedDuration
    }
}
