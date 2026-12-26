import Foundation
#if canImport(OSLog)
import OSLog
#endif
import Observation
import SwiftUI
#if !SKIP && !os(Android)
import AVFoundation
import MediaPlayer
#if os(iOS)
import UIKit
import BackgroundTasks
import WidgetKit
#endif
#endif

extension AudioPlayerService {
    // MARK: - Sleep Timer

    public var isSleepTimerActive: Bool {
        sleepTimer.isActive
    }

    public func startSleepTimer(duration: TimeInterval) {
        sleepTimer.chimeEnabled = AppState.shared.settings.sleepTimerChimeEnabled
        // Seconds are passed through untouched. Rounding to whole minutes here
        // made "End of Chapter" stop playback early -- see setSleepTimer(seconds:).
        sleepTimer.setSleepTimer(seconds: duration) { [weak self] in
            self?.pause()
        }
    }

    /// Resets the sleep timer back to its initial countdown.
    /// Resumes playback if playback had been paused when the timer finished.
    @discardableResult
    public func resetSleepTimer() -> Bool {
        let didReset = sleepTimer.resetSleepTimer()
        if didReset && !isPlaying {
            play()
        }
        return didReset
    }

    public func stopSleepTimer() {
        sleepTimer.stopSleepTimer()
    }

    /// Extends the sleep timer by a given number of seconds if active.
    @discardableResult
    public func extendSleepTimer(by seconds: TimeInterval) -> Bool {
        sleepTimer.extendSleepTimer(by: seconds)
    }
}
