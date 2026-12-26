import Foundation
import Observation
#if !SKIP && os(iOS)
import AudioToolbox
import UIKit
#endif

@Observable
@MainActor
public class AudioPlayerSleepTimer {
    public var remaining: TimeInterval?
    public private(set) var initialDuration: TimeInterval?
    public var chimeEnabled: Bool = true
    private var onCompleteCallback: (@MainActor () -> Void)?
    private var timer: Timer?

    public init() {}

    public var isActive: Bool {
        remaining != nil
    }

    /// - Parameter seconds: Duration in **seconds**, not minutes. "End of
    ///   Chapter" arms the timer with the exact remaining chapter time, which is
    ///   almost never a whole number of minutes; taking `Int` minutes here
    ///   truncated 8m45s down to 8 (playback stopped 45s early) and mapped
    ///   anything under a minute to 0, which the first tick treats as already
    ///   elapsed and so paused playback after ~1s.
    public func setSleepTimer(seconds: TimeInterval, onComplete: @escaping @MainActor () -> Void) {
        stopSleepTimer(clearInitial: false)
        let duration = max(1, seconds)
        remaining = duration
        initialDuration = duration
        onCompleteCallback = onComplete

        // ── Single scheduling mechanism: the repeating Timer ──
        // The Timer is the only countdown scheduler (it Skip-transpiles
        // as-is; no Task.sleep loop, so the 1s cadence and the
        // decrement-by-1 semantics cannot drift or double-tick). The Task
        // below is purely the isolation bridge from the Timer's nonisolated
        // block back to this @MainActor type — never a scheduler. All tick
        // logic lives in tick(onComplete:), which preserves the original
        // semantics exactly: chime once at 16s remaining, graceful volume
        // fade over the final 15 seconds, stop + complete once at <= 1s.
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.tick(onComplete: onComplete)
            }
        }
    }

    /// One 1-second tick of the countdown; body is the former inline timer
    /// block verbatim. `onComplete` is the callback captured when the timer
    /// was armed (same strong capture as before), so expiry fires exactly the
    /// closure handed to setSleepTimer.
    private func tick(onComplete: @MainActor () -> Void) {
        guard let r = remaining else { return }
        if r <= 1 {
            stopTimerInternal()
            AudioPlayerService.shared.setVolume(1.0)
            onComplete()
        } else {
            remaining = r - 1
            // Play subtle chime when fade-out starts at 15s remaining
            if r == 16 && chimeEnabled {
                playSleepTimerChime()
            }
            // Graceful volume fade-out in final 15 seconds
            if r <= 16 {
                let fadeFactor = max(0.05, Float(r - 1) / 15.0)
                AudioPlayerService.shared.setVolume(fadeFactor)
            }
        }
    }

    /// Resets the sleep timer countdown back to its configured initial duration.
    /// Returns true if the timer was successfully reset.
    @discardableResult
    public func resetSleepTimer() -> Bool {
        guard let initial = initialDuration, let onComplete = onCompleteCallback else { return false }
        AudioPlayerService.shared.setVolume(1.0)
        setSleepTimer(seconds: initial, onComplete: onComplete)
        return true
    }

    /// Extends the active sleep timer by a given number of seconds.
    @discardableResult
    public func extendSleepTimer(by seconds: TimeInterval) -> Bool {
        guard let r = remaining else { return false }
        let newDuration = r + seconds
        remaining = newDuration
        initialDuration = max(initialDuration ?? 0, newDuration)
        AudioPlayerService.shared.setVolume(1.0)
        return true
    }

    private func stopTimerInternal() {
        timer?.invalidate()
        timer = nil
        remaining = nil
    }

    public func stopSleepTimer(clearInitial: Bool = true) {
        stopTimerInternal()
        AudioPlayerService.shared.setVolume(1.0)
        if clearInitial {
            initialDuration = nil
            onCompleteCallback = nil
        }
    }

    public func format() -> String {
        guard let r = remaining else { return "" }
        let minutes = Int(r) / 60
        let seconds = Int(r) % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }

    public func playSleepTimerChime() {
        #if !SKIP && os(iOS)
        AudioServicesPlaySystemSound(1057)
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        #endif
    }
}
