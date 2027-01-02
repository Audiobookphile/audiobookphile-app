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

@Observable
@MainActor
public class AudioPlayerService: AudioPlayerServiceProtocol {
    let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Audiobookphile", category: "AudioPlayer")
    public static let shared = AudioPlayerService()

    public var session: PlaybackSession?
    public var isPlaying = false
    public var isBuffering = false
    public var currentTime: TimeInterval = 0
    public var playbackRate: Float = 1.0
    public var duration: TimeInterval = 0
    public var playbackError: Error?

    /// User playback *intent*: true between an explicit play (or an autoplay
    /// start) and an explicit pause / end-of-book.
    ///
    /// ── WHY THIS IS SEPARATE FROM `isPlaying` ──
    /// `isPlaying` mirrors AVPlayer's `timeControlStatus`, which is *not* a
    /// reliable record of intent: AVPlayer transiently reports `.paused`
    /// while it swaps items (queue top-up, track advance, item rebuild).
    /// The old code cleared `isPlaying` on that transient pause, and then
    /// resumed via `handleItemReady` -> `if self.isPlaying { self.play() }`.
    /// The flag that got cleared by the transient was the same flag gating the
    /// resume, so the player latched into "not playing and not allowed to
    /// start" -- the reported "plays for a second, then pauses and never
    /// comes back".
    ///
    /// Intent is therefore the authoritative input to every resume path, and
    /// `isPlaying` is derived from the transport as an output for the UI.
    public internal(set) var isPlayRequested = false

    /// Set by the only two paths that may end playback on purpose: an explicit
    /// `pause()` (user tap, interruption) and reaching the end of the book.
    /// Everything else that makes AVPlayer report `.paused` is transient.
    var isExplicitlyPaused = false
    // MARK: - Monotonic Seek Transaction Epochs
    /**
     * ── ARCHITECTURAL INVARIANT: PLAYBACK TIMELINE & SEEK INTEGRITY ──
     * 1. Monotonicity: Time updates from periodic observers MUST be rejected 
     *    while an active seek transaction is unresolved (activeSeekEpoch != acknowledgedSeekEpoch).
     * 2. Inclusive Boundaries: Track indexing MUST evaluate the final track
     *    inclusively (`targetTime <= trackEnd`) to prevent 100% end-of-book drops.
     * 3. Transient Guard: While AVPlayerItem buffers, `currentTime` MUST hold
     *    the target seek time and never fall back to `0.0`.
     */
    public internal(set) var activeSeekEpoch: UInt64 = 0
    public internal(set) var acknowledgedSeekEpoch: UInt64 = 0

    public var isSeeking: Bool {
        activeSeekEpoch != acknowledgedSeekEpoch
    }
    
    var currentTrackIndex = 0
    var retryCount = 0
    var pendingSeekTimeWithinTrack: TimeInterval?
    /// Dedupe key for the last WidgetKit timeline reload (budget protection).
    var lastWidgetReloadKey: String?
    /// Timestamp when playback was paused, used for smart rewind calculation.
    var lastPausedAt: Date?

    /// UserDefaults key for the pause timestamp. A pause is remembered across
    /// app launches (and long car sittings) so resuming hours later still
    /// triggers the smart rewind and the resume banner.
    nonisolated static let lastPausedAtKey = "abp_lastPausedAt"

    /// Store the pause timestamp so it survives a relaunch; `nil` clears it.
    func persistPauseTimestamp(_ date: Date?) {
        if let date {
            UserDefaults.standard.set(date.timeIntervalSince1970, forKey: Self.lastPausedAtKey)
        } else {
            UserDefaults.standard.removeObject(forKey: Self.lastPausedAtKey)
        }
    }

    /// The persisted pause timestamp, when one exists.
    func persistedPauseTimestamp() -> Date? {
        let stored = UserDefaults.standard.double(forKey: Self.lastPausedAtKey)
        return stored > 0 ? Date(timeIntervalSince1970: stored) : nil
    }

    /// Persists the current session metadata and position synchronously so a
    /// long pause (or OS termination between drives) can restore Now Playing
    /// and resume seamlessly on the next Play command.
    func persistLastPlayedSnapshot(pausedAt: Date? = nil) {
        guard let session = session else { return }
        let snapshot = LastPlayedSnapshot(
            libraryItemId: session.libraryItemId,
            episodeId: session.episodeId,
            title: session.displayTitle,
            author: session.displayAuthor,
            currentTime: currentTime,
            duration: duration > 0 ? duration : session.duration,
            playbackRate: playbackRate > 0 ? playbackRate : 1.0,
            pausedAt: pausedAt ?? lastPausedAt ?? persistedPauseTimestamp()
        )
        LastPlayedSnapshot.save(snapshot)
    }

    /// Registers remote command targets immediately so Bluetooth / Tesla
    /// steering-wheel Play commands route to Audiobookphile even before a
    /// session is actively loaded after a relaunch.
    func registerRemoteCommands() {
        #if !SKIP && !os(Android)
        nowPlayingManager.setupRemoteCommandCenter(
            handlers: .init(
                onPlay: { [weak self] in self?.handleRemotePlayCommand() },
                onPause: { [weak self] in self?.pause() },
                onTogglePlayPause: { [weak self] in self?.handleRemoteTogglePlayPause() },
                onSkipForward: { [weak self] interval in self?.skipForward(Int(interval)) },
                onSkipBackward: { [weak self] interval in self?.skipBackward(Int(interval)) },
                onSeek: { [weak self] time in self?.seek(to: time) }
            )
        )
        #endif
    }

    /// Restores the last paused book's Now Playing card on launch so the lock
    /// screen and car head unit keep Audiobookphile as the active paused app.
    private func restoreNowPlayingSnapshotOnLaunch() {
        #if !SKIP && !os(Android)
        guard let snapshot = LastPlayedSnapshot.load() else { return }
        if lastPausedAt == nil {
            lastPausedAt = snapshot.pausedAt ?? persistedPauseTimestamp()
        }
        nowPlayingManager.setupNowPlayingInfo(
            title: snapshot.title,
            author: snapshot.author,
            duration: snapshot.duration,
            currentTime: snapshot.currentTime,
            playbackRate: snapshot.playbackRate,
            isPlaying: false
        )
        #endif
    }

    /// Monotonic id of the newest play request. A session that comes back after
    /// a newer play request was issued is stale and must not replace the book
    /// the user actually chose.
    var sessionRequestGeneration: UInt64 = 0
    /// Number of explicit play requests currently awaiting a session response.
    /// Used so a background car-connect restore never races ahead of a tap the
    /// user just made.
    var playRequestsInFlight = 0


    // Sub-Managers
    public let bookmarkManager = AudioPlayerBookmarkManager()
    public let sleepTimer = AudioPlayerSleepTimer()
    public let syncManager = AudioPlayerSyncManager()
    public let nowPlayingManager = AudioPlayerNowPlayingManager()
    public let engine = AudioPlayerEngine()

    public var bookmarks: [Bookmark] = []
    public var playbackQueue: [PlaybackSession] = []

    public func addToPlaybackQueue(session: PlaybackSession) {
        playbackQueue.append(session)
    }

    public func playNextInPlaybackQueue(session: PlaybackSession) {
        playbackQueue.removeAll { $0.id == session.id }
        playbackQueue.insert(session, at: 0)
    }

    public func removeFromPlaybackQueue(at index: Int) {
        guard index >= 0 && index < playbackQueue.count else { return }
        playbackQueue.remove(at: index)
    }

    public func movePlaybackQueueItem(fromIndex: Int, toIndex: Int) {
        guard fromIndex >= 0 && fromIndex < playbackQueue.count,
              toIndex >= 0 && toIndex < playbackQueue.count,
              fromIndex != toIndex else { return }
        let item = playbackQueue.remove(at: fromIndex)
        playbackQueue.insert(item, at: toIndex)
    }

    public func clearPlaybackQueue() {
        playbackQueue.removeAll()
    }

    public var totalQueueDuration: TimeInterval {
        playbackQueue.compactMap { $0.duration }.reduce(0, +)
    }
    
    public var sleepTimerRemaining: TimeInterval? {
        sleepTimer.remaining
    }

    private init() {
        #if os(iOS)
        // Audio session activation is deferred to play(): calling
        // setCategory/setActive during the first render cost launch time and
        // stole audio focus from other apps before the user pressed play.

        NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            // Load-bearing hop: the NotificationCenter block is nonisolated;
            // this Task is the bridge back to the @MainActor service.
            Task { @MainActor in
                self?.persistLastPlayedSnapshot()
                self?.syncManager.syncProgressImmediately(getSessionData: { [weak self] in
                    return (self?.session, self?.currentTime ?? 0, self?.duration ?? 0)
                }, onSyncComplete: { [weak self] in
                    self?.syncWidgetState()
                })
                self?.syncManager.enqueueOfflineSyncOnBackground()
            }
        }

        NotificationCenter.default.addObserver(forName: UIApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            // Load-bearing hop: the NotificationCenter block is nonisolated;
            // this Task is the bridge back to the @MainActor service.
            Task { @MainActor in
                self?.persistLastPlayedSnapshot()
                self?.syncManager.syncProgressImmediately(getSessionData: { [weak self] in
                    return (self?.session, self?.currentTime ?? 0, self?.duration ?? 0)
                }, onSyncComplete: { [weak self] in
                    self?.syncWidgetState()
                })
            }
        }
        #endif

        setupEngineCallbacks()
        registerRemoteCommands()
        restoreNowPlayingSnapshotOnLaunch()
    }
    
    private func setupEngineCallbacks() {
        engine.onTimeControlStatusChanged = { [weak self] playing, buffering in
            guard let self = self else { return }
            // The whole "plays for a second then pauses" bug lived in this
            // branch. The rule now lives in PlaybackTransportState so it can be
            // asserted without a live AVPlayer; see that type for why the
            // transient `.paused` must not be allowed to revoke intent.
            let resolved = PlaybackTransportState.resolve(
                transportPlaying: playing,
                transportBuffering: buffering,
                isPlayRequested: self.isPlayRequested,
                isExplicitlyPaused: self.isExplicitlyPaused
            )
            self.isPlaying = resolved.isPlaying
            self.isBuffering = resolved.isBuffering
            if case .playing(let isBuffering) = resolved, !isBuffering {
                self.retryCount = 0
            }
            self.syncWidgetState()
        }
        
        engine.onCurrentItemChanged = { [weak self] item in
            self?.handleCurrentItemChanged(item)
        }
        
        engine.onPeriodicTimeUpdate = { [weak self] time in
            self?.handlePeriodicTimeUpdate(time: time)
        }
        
        engine.onItemReady = { [weak self] item in
            self?.handleItemReady(item)
        }
        
        engine.onItemFailed = { [weak self] error in
            self?.handlePlaybackFailure(error: error)
        }
        
        engine.onItemDidPlayToEndTime = { [weak self] _ in
            self?.handleItemDidPlayToEndTime()
        }
        
        engine.onItemStalled = { [weak self] in
            self?.handlePlaybackStalled()
        }
        
        engine.onAudioRouteLost = { [weak self] in
            self?.pause()
        }

        engine.onAudioRouteConnected = { [weak self] in
            self?.autoResumeForCarConnect()
        }
        
        engine.onAudioInterruptionBegan = { [weak self] in
            self?.pause()
        }
        
        engine.onAudioInterruptionEnded = { [weak self] shouldResume in
            if shouldResume { self?.play() }
        }
    }
    
}
