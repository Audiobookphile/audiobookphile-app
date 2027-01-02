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
    public func play() {
        guard session != nil else { return }
        // Configure the non-mixable `.playback` session and seize audio focus
        // before starting so Apple Music / Spotify / CarPlay are interrupted.
        applySmartRewindIfNeeded()
        isPlayRequested = true
        isExplicitlyPaused = false
        isPlaying = true
        engine.play(rate: playbackRate)
        persistLastPlayedSnapshot(pausedAt: nil)
        TelemetryService.shared.captureBreadcrumb("playback resumed", level: .info, tags: ["area": "player"])
        #if !SKIP && !os(Android)
        nowPlayingManager.updateNowPlaying(rate: playbackRate, elapsedTime: currentTime)
        #endif
        syncWidgetState()
    }

    /// Handles a Play command coming from Bluetooth / Tesla steering wheel /
    /// Lock Screen. If the app was relaunched after a long pause and no
    /// session is loaded in memory, restores the persisted last-played book
    /// and seizes audio focus immediately.
    func handleRemotePlayCommand() {
        if session != nil {
            play()
            return
        }
        guard playRequestsInFlight == 0 else { return }
        let snapshot = LastPlayedSnapshot.load()
        guard let libraryItemId = snapshot?.libraryItemId ?? UserDefaults.standard.string(forKey: LastPlayedKeys.libraryItemId) else {
            return
        }
        let episodeId = snapshot?.episodeId ?? UserDefaults.standard.string(forKey: LastPlayedKeys.episodeId)
        logger.info("Remote Play received with no loaded session — restoring last played book \(libraryItemId)")
        engine.ensureAudioSessionActive()
        Task {
            guard self.session == nil else {
                self.play()
                return
            }
            do {
                guard let restored = try await self.requestSessionForPlayback(
                    libraryItemId: libraryItemId,
                    episodeId: episodeId
                ) else { return }
                // If we paused offline in a garage and the server position lags
                // behind our local snapshot, honor the local paused position.
                if let snapshot, snapshot.libraryItemId == restored.libraryItemId,
                   snapshot.currentTime > restored.currentTime + 1.0,
                   restored.duration <= 0 || snapshot.currentTime < restored.duration {
                    UserDefaults.standard.set(snapshot.currentTime, forKey: "pendingSeekTime-\(restored.id)")
                }
                self.startPlayback(session: restored)
            } catch {
                self.logger.error("Failed to restore last played book on remote Play: \(error.localizedDescription)")
            }
        }
    }

    func handleRemoteTogglePlayPause() {
        if isPlaying {
            pause()
        } else {
            handleRemotePlayCommand()
        }
    }

    /// Rewinds audio progressively on resume if enabled and elapsed pause time warrants it:
    /// - >= 2 hours: 30s
    /// - >= 30 mins: user-configured smartRewindSeconds (default 20s)
    /// - >= 2 mins: 10s
    private func applySmartRewindIfNeeded() {
        // The pause timestamp is persisted, so a pause that spans an app
        // relaunch (or a long car sitting) still applies the rewind.
        guard let pausedAt = lastPausedAt ?? persistedPauseTimestamp() else { return }
        lastPausedAt = nil
        persistPauseTimestamp(nil)

        guard AppState.shared.settings.smartRewindEnabled else { return }

        let elapsed = Date().timeIntervalSince(pausedAt)
        var rewindSeconds: TimeInterval = 0
        if elapsed >= 7200 { // >= 2 hours
            rewindSeconds = 30
        } else if elapsed >= 1800 { // >= 30 mins
            rewindSeconds = TimeInterval(AppState.shared.settings.smartRewindSeconds)
        } else if elapsed >= 120 { // >= 2 mins
            rewindSeconds = 10
        }

        if rewindSeconds > 0 && currentTime > 0 {
            let target = max(0, currentTime - rewindSeconds)
            logger.info("Smart rewind: rewound \(rewindSeconds)s to \(target)s (paused for \(Int(elapsed))s)")
            seek(to: target)
        }
    }

    /// Manual retry after a surfaced playback failure (error overlay button).
    /// Asynchronously requests a fresh playback session from the server to renew
    /// presigned URLs, with automatic fallback to local tracks if network is unavailable.
    public func retryCurrentTrack() {
        guard let session = session, !session.audioTracks.isEmpty else { return }
        playbackError = nil
        retryCount = 0
        Task {
            do {
                logger.info("Manual retry triggered: refreshing playback session for \(session.libraryItemId)...")
                guard let refreshed = try await self.requestSessionForPlayback(
                    libraryItemId: session.libraryItemId,
                    episodeId: session.episodeId
                ) else { return }
                self.session = refreshed
                let trackInfo = self.findTrackIndexAndOffset(for: self.currentTime)
                self.currentTrackIndex = trackInfo.index
                self.loadQueue(from: trackInfo.index, seekTimeWithinTrack: trackInfo.offset, autoPlay: true)
                self.isPlayRequested = true
                self.isExplicitlyPaused = false
                self.isPlaying = true
            } catch {
                logger.error("Session refresh during retry failed (\(error.localizedDescription)); attempting local queue reload...")
                let index = min(self.currentTrackIndex, session.audioTracks.count - 1)
                self.currentTrackIndex = index
                let track = session.audioTracks[index]
                let seekTime = max(0, self.currentTime - track.startOffset)
                self.loadQueue(from: index, seekTimeWithinTrack: seekTime, autoPlay: true)
                self.isPlayRequested = true
                self.isExplicitlyPaused = false
                self.isPlaying = true
            }
        }
    }

    public func pause() {
        let now = Date()
        lastPausedAt = now
        persistPauseTimestamp(now)
        isPlayRequested = false
        isExplicitlyPaused = true
        isPlaying = false
        engine.pause()
        persistLastPlayedSnapshot(pausedAt: now)
        TelemetryService.shared.captureBreadcrumb("playback paused", level: .info, tags: ["area": "player"])
        #if !SKIP && !os(Android)
        nowPlayingManager.updateNowPlaying(rate: 0.0, elapsedTime: currentTime)
        #endif
        syncManager.debounceProgressSync(getSessionData: { [weak self] in
            return (self?.session, self?.currentTime ?? 0, self?.duration ?? 0)
        }, onSyncComplete: { [weak self] in
            self?.syncWidgetState()
        })
        syncWidgetState()
    }

    public func togglePlayPause() {
        if isPlaying {
            pause()
        } else {
            play()
        }
    }

    public func skipForward(_ seconds: Int = 15) {
        seek(to: currentTime + TimeInterval(seconds))
    }

    public func skipBackward(_ seconds: Int = 15) {
        seek(to: max(0, currentTime - TimeInterval(seconds)))
    }

    public func setPlaybackRate(_ rate: Float) {
        self.playbackRate = rate
        if let session = session, AppState.shared.settings.perBookPlaybackSpeedEnabled {
            UserDefaults.standard.set(rate, forKey: "perBookPlaybackRate-\(session.libraryItemId)")
        }
        #if !SKIP && !os(Android)
        if isPlaying {
            engine.play(rate: rate)
            nowPlayingManager.updateNowPlaying(rate: rate, elapsedTime: currentTime)
        }
        #endif
    }

    public func seek(to time: TimeInterval) {
        guard let session = session else { return }

        let effectiveDur = duration > 0 ? duration : (session.duration > 0 ? session.duration : session.audioTracks.reduce(0) { $0 + $1.duration })
        let targetTime = effectiveDur > 0 ? max(0, min(time, effectiveDur)) : max(0, time)
        self.currentTime = targetTime
        
        activeSeekEpoch &+= 1
        let thisEpoch = activeSeekEpoch
        
        #if !SKIP && !os(Android)
        nowPlayingManager.updateNowPlaying(elapsedTime: targetTime)
        #endif
        
        syncWidgetState()

        let trackInfo = findTrackIndexAndOffset(for: targetTime)

        #if !SKIP && !os(Android)
        if trackInfo.index == currentTrackIndex && engine.currentItem != nil {
            if let item = engine.currentItem as? AVPlayerItem, item.status == .readyToPlay {
                let wasPlaying = self.isPlaying
                let seekId = UUID()
                
                if wasPlaying {
                    engine.pause()
                }
                
                executeSeek(to: trackInfo.offset, seekId: seekId, wasPlaying: wasPlaying, epoch: thisEpoch)
            } else {
                // Item is still loading, defer the seek until it is ready
                self.pendingSeekTimeWithinTrack = trackInfo.offset
            }
        } else {
            loadQueue(from: trackInfo.index, seekTimeWithinTrack: trackInfo.offset, autoPlay: isPlaying, epoch: thisEpoch)
        }
        #endif
        
        syncManager.debounceProgressSync(getSessionData: { [weak self] in
            return (self?.session, self?.currentTime ?? 0, self?.duration ?? 0)
        }, onSyncComplete: { [weak self] in
            self?.syncWidgetState()
        })
    }

    func findTrackIndexAndOffset(for targetTime: TimeInterval) -> (index: Int, offset: TimeInterval) {
        guard let session = session, !session.audioTracks.isEmpty else { return (0, 0) }
        
        let totalDuration = session.audioTracks.last.map { $0.startOffset + $0.duration } ?? 0
        let clampedTarget = totalDuration > 0 ? max(0, min(targetTime, totalDuration)) : max(0, targetTime)
        
        for (index, track) in session.audioTracks.enumerated() {
            let isLast = index == session.audioTracks.count - 1
            let trackEnd = track.startOffset + track.duration
            if clampedTarget >= track.startOffset && (isLast ? clampedTarget <= trackEnd : clampedTarget < trackEnd) {
                let offset = max(0, min(track.duration, clampedTarget - track.startOffset))
                return (index, offset)
            }
        }
        let lastIdx = session.audioTracks.count - 1
        let track = session.audioTracks[lastIdx]
        let offset = max(0, min(track.duration, clampedTarget - track.startOffset))
        return (lastIdx, offset)
    }
}
