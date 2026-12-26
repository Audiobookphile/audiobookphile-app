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
    // MARK: - Sync Passthroughs
    
    public func flushOfflineProgressQueue() async {
        await syncManager.flushOfflineProgressQueue()
    }
    
    // MARK: - Engine Passthroughs

    public func setVolume(_ volume: Float) {
        #if !SKIP && !os(Android)
        engine.player?.volume = max(0.0, min(1.0, volume))
        #endif
    }
    
    public func applyAudioDSP() {
        engine.applyAudioDSP()
    }
    
    public func reconfigureAudioSession() {
        engine.reconfigureAudioSession()
    }

    // MARK: - Widget State Sync

    func syncWidgetState() {
        guard let session = session, let defaults = UserDefaults(suiteName: EnvironmentConfig.appGroupIdentifier) else { return }

        var currentChapterName = "Reading"
        for chapter in session.chapters {
            if currentTime >= chapter.start && currentTime < chapter.end {
                currentChapterName = chapter.title
                break
            }
        }

        let stateDict: [String: Any] = [
            "bookTitle": session.displayTitle,
            "author": session.displayAuthor,
            "chapterName": currentChapterName,
            "progress": currentTime,
            "duration": duration,
            "isPlaying": isPlaying,
            "updatedAt": Date().timeIntervalSince1970
        ]
        defaults.set(stateDict, forKey: "audiobookWidgetState")

        // The widget timeline uses .never, so it only refreshes when the app
        // explicitly asks. But WidgetKit's reload budget is ~40-70/day and
        // this method fires on every 15s sync tick — reloading each time
        // would exhaust the budget within ~20 minutes of listening, after
        // which iOS throttles ALL widget updates. Reload only when the
        // visible state meaningfully changed: play-state flip, chapter
        // change, or a 5-minute progress bucket.
        #if os(iOS) && !SKIP
        let reloadKey = "\(isPlaying)|\(currentChapterName)|\(Int(currentTime / 300))"
        if reloadKey != lastWidgetReloadKey {
            lastWidgetReloadKey = reloadKey
            WidgetCenter.shared.reloadAllTimelines()
        }
        #endif
    }
}
