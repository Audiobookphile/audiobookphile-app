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
    // MARK: - Playback Control
    
    public func closeSession() async {
        if let activeSession = self.session {
            syncManager.recordClosedSession(session: activeSession, syncTime: self.currentTime, syncDuration: self.duration)
            pause()
            syncManager.stopSyncTimer()
            stopSleepTimer()

            #if !SKIP && !os(Android)
            engine.cleanup()
            #endif
            self.session = nil
            // An explicit close is a stop: don't let a later car connect
            // resurrect a book the user dismissed.
            UserDefaults.standard.removeObject(forKey: LastPlayedKeys.libraryItemId)
            UserDefaults.standard.removeObject(forKey: LastPlayedKeys.episodeId)
        }
    }

    enum LastPlayedKeys {
        static let libraryItemId = "abp_lastPlayedLibraryItemId"
        static let episodeId = "abp_lastPlayedEpisodeId"
    }

    /// Requests a playback session and returns it only if this is still the
    /// newest play request.
    ///
    /// Pressing Play on book A and quickly on book B can return A's session
    /// after B's — the UI then shows B (Sapiens) while A's audio (Dark
    /// Psychology) plays. The web player already guards this race with
    /// `isStaleSessionResponse`; the app had no equivalent. A superseded
    /// response is closed server-side and discarded (returns nil).
    public func requestSessionForPlayback(
        libraryItemId: String,
        episodeId: String? = nil
    ) async throws -> PlaybackSession? {
        sessionRequestGeneration &+= 1
        let generation = sessionRequestGeneration
        playRequestsInFlight += 1
        defer { playRequestsInFlight = max(0, playRequestsInFlight - 1) }
        do {
            let session = try await AudiobookphileAPI.shared.startPlaybackSession(
                libraryItemId: libraryItemId,
                episodeId: episodeId
            )
            guard generation == sessionRequestGeneration else {
                logger.info("Discarding stale playback session \(session.id) for \(session.libraryItemId) — superseded by a newer play request")
                Task {
                    try? await AudiobookphileAPI.shared.closePlaybackSession(
                        sessionId: session.id,
                        currentTime: session.currentTime,
                        duration: session.duration
                    )
                }
                return nil
            }
            return session
        } catch {
            // A failure from a superseded request is not the user's current
            // intent either — don't surface it or clear the active book.
            if generation != sessionRequestGeneration { return nil }
            throw error
        }
    }

    public func startPlayback(session: PlaybackSession) {
        // Explicitly starting playback supersedes any play request still in
        // flight (e.g. a queued restore or an earlier tap).
        sessionRequestGeneration &+= 1
        // Capture the outgoing session BEFORE swapping state. The old code
        // spawned `Task { await closeSession() }` which reads `self.session`
        // at execution time — by then it points at the NEW session, so the
        // "cleanup" paused the new engine and engine.cleanup() destroyed the
        // freshly built playback queue (dead/frozen player).
        let outgoingSession = self.session
        let outgoingTime = self.currentTime
        let outgoingDuration = self.duration

        logger.info("startPlayback called - session id: \(session.id)")

        self.session = session
        // Remember the last book so a car connect (or cold start after the
        // app was relaunched) can restore it — see autoResumeForCarConnect().
        UserDefaults.standard.set(session.libraryItemId, forKey: LastPlayedKeys.libraryItemId)
        if let episodeId = session.episodeId {
            UserDefaults.standard.set(episodeId, forKey: LastPlayedKeys.episodeId)
        } else {
            UserDefaults.standard.removeObject(forKey: LastPlayedKeys.episodeId)
        }

        // Persist the replaced session's listening position. Deliberately does
        // NOT touch the shared engine, sync timers, or player state — those now
        // belong to the incoming session.
        if let outgoing = outgoingSession, outgoing.id != session.id {
            Task { [weak self] in
                self?.syncManager.recordClosedSession(
                    session: outgoing,
                    syncTime: outgoingTime,
                    syncDuration: outgoingDuration
                )
            }
        }
        let tracksDuration = session.audioTracks.last.map { $0.startOffset + $0.duration } ?? session.audioTracks.reduce(0) { $0 + $1.duration }
        self.duration = tracksDuration > 0 ? tracksDuration : session.duration
        self.currentTime = session.currentTime
        // Starting a book IS a play request: record the intent so a transient
        // `.paused` while the first item loads cannot be mistaken for the user
        // hitting pause.
        self.isPlayRequested = true
        self.isExplicitlyPaused = false
        self.isPlaying = true
        self.bookmarks = []
        // A fresh session invalidates any failure from the previous one —
        // otherwise the error overlay from a broken book would linger over
        // the newly opened one.
        self.playbackError = nil
        self.retryCount = 0
        self.lastPausedAt = nil
        self.persistPauseTimestamp(nil)

        Task {
            let fetched = await bookmarkManager.fetchBookmarks(libraryItemId: session.libraryItemId)
            self.bookmarks = fetched
        }

        if AppState.shared.settings.perBookPlaybackSpeedEnabled {
            let savedRate = UserDefaults.standard.float(forKey: "perBookPlaybackRate-\(session.libraryItemId)")
            if savedRate >= 0.25 && savedRate <= 4.0 {
                self.playbackRate = savedRate
            } else if session.playbackRate >= 0.25 && session.playbackRate <= 4.0 {
                self.playbackRate = session.playbackRate
            } else {
                self.playbackRate = Float(AppState.shared.settings.defaultPlaybackSpeed)
            }
        } else {
            self.playbackRate = session.playbackRate > 0 ? session.playbackRate : Float(AppState.shared.settings.defaultPlaybackSpeed)
        }
        syncManager.setLastSyncedTime(session.currentTime)

        let pendingKey = "pendingSeekTime-\(session.id)"
        if let pendingSeek = UserDefaults.standard.value(forKey: pendingKey) as? TimeInterval {
            self.currentTime = pendingSeek
            UserDefaults.standard.removeObject(forKey: pendingKey)
        }

        let trackInfo = findTrackIndexAndOffset(for: currentTime)
        self.currentTrackIndex = trackInfo.index

        #if !SKIP && !os(Android)
        nowPlayingManager.setupNowPlayingInfo(
            title: session.displayTitle,
            author: session.displayAuthor,
            duration: session.duration,
            currentTime: currentTime,
            playbackRate: playbackRate
        )
        nowPlayingManager.setupRemoteCommandCenter(
            onPlay: { [weak self] in self?.play() },
            onPause: { [weak self] in self?.pause() },
            onSkipForward: { [weak self] interval in self?.skipForward(Int(interval)) },
            onSkipBackward: { [weak self] interval in self?.skipBackward(Int(interval)) },
            onSeek: { [weak self] time in self?.seek(to: time) }
        )
        loadQueue(from: trackInfo.index, seekTimeWithinTrack: trackInfo.offset, autoPlay: true)
        #endif
        self.isPlayRequested = true
        self.isExplicitlyPaused = false
        self.isPlaying = true
        #if !SKIP && !os(Android)
        nowPlayingManager.updateNowPlaying(rate: playbackRate)
        #endif
        syncWidgetState()
        
        syncManager.startSyncTimer(getSessionData: { [weak self] in
            return (self?.session, self?.currentTime ?? 0, self?.duration ?? 0)
        }, onSyncComplete: { [weak self] in
            self?.syncWidgetState()
        })

        // Auto-download the book being listened to, so it is available offline
        // and can be auto-removed when finished (Auto-Delete Finished Downloads).
        if AppState.shared.settings.autoDownloadOnPlay {
            let libraryItemId = session.libraryItemId
            let title = session.displayTitle
            // Enclosing scope is already @MainActor; the Task inherits the
            // main actor, so the explicit hop would be redundant.
            Task {
                await DownloadService.shared.downloadBook(libraryItemId: libraryItemId, title: title)
            }
        }
    }

    /// Resumes the loaded book when a Bluetooth/CarPlay route connects so the
    /// car plays the audiobook rather than the system Music app. If no book is
    /// loaded (e.g. the app was relaunched), the last played book is restored
    /// and resumed. Controlled by the "Auto Resume" setting; never overrides
    /// active playback.
    func autoResumeForCarConnect() {
        let settings = AppState.shared.settings
        if CarAutoResumePolicy.shouldResume(
            isCarAudioRoute: true,
            autoResumeEnabled: settings.autoResume,
            hasLoadedSession: session != nil,
            isPlaying: isPlaying
        ) {
            logger.info("Car audio route connected — auto-resuming the loaded audiobook")
            reconfigureAudioSession()
            play()
            return
        }

        let lastItemId = UserDefaults.standard.string(forKey: LastPlayedKeys.libraryItemId)
        let shouldRestore = CarAutoResumePolicy.shouldRestoreLastSession(
            isCarAudioRoute: true,
            autoResumeEnabled: settings.autoResume,
            hasLoadedSession: session != nil,
            hasLastPlayedItem: lastItemId != nil,
            isPlaying: isPlaying
        )
        guard shouldRestore, let libraryItemId = lastItemId else { return }
        let lastEpisodeId = UserDefaults.standard.string(forKey: LastPlayedKeys.episodeId)
        logger.info("Car audio route connected with no loaded session — restoring last played book")
        // Enclosing scope is already @MainActor; the Task inherits the main
        // actor, so the explicit hop would be redundant.
        Task {
            // Never let a route-connect restore overtake a book the user just
            // asked for (tap in flight) or replace a loaded session.
            guard self.session == nil, self.playRequestsInFlight == 0 else { return }
            do {
                guard let restored = try await self.requestSessionForPlayback(
                    libraryItemId: libraryItemId,
                    episodeId: lastEpisodeId
                ) else { return }
                self.reconfigureAudioSession()
                self.startPlayback(session: restored)
            } catch {
                self.logger.error("Could not restore last played book for car connect: \(error.localizedDescription)")
            }
        }
    }
}
