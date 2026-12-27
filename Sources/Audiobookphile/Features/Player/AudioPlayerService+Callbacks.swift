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
    // MARK: - Callbacks

    func handleCurrentItemChanged(_ item: AVPlayerItem?) {
        guard let session = session else { return }
        guard let item = item else {
            // `currentItem == nil` is emitted transiently while the queue is
            // rebuilt (top-up, track advance), not only at the end of a book.
            // Treating it as end-of-book called pause() and stopped playback
            // mid-book -- the second half of the "plays, then pauses" report.
            // Only conclude end-of-book when we were not asked to keep playing.
            if !isPlayRequested && currentTrackIndex >= session.audioTracks.count - 1 && activeSeekEpoch == acknowledgedSeekEpoch {
                handleItemDidPlayToEndTime()
            }
            return
        }

        if let asset = item.asset as? AVURLAsset,
           let matchedIndex = session.audioTracks.firstIndex(where: {
               getFullTrackURL(from: $0.contentUrl, libraryItemId: session.libraryItemId) == asset.url
           }) {
            if matchedIndex != currentTrackIndex {
                currentTrackIndex = matchedIndex
            }
        }

        topUpQueue()
        #if !SKIP && !os(Android)
        nowPlayingManager.updateNowPlaying(rate: isPlaying ? playbackRate : 0.0, elapsedTime: currentTime)
        #endif
    }
    
    func handlePeriodicTimeUpdate(time: CMTime) {
        guard isPlaying, activeSeekEpoch == acknowledgedSeekEpoch, let session = session, currentTrackIndex < session.audioTracks.count else { return }
        let track = session.audioTracks[currentTrackIndex]
        let absoluteTime = track.startOffset + time.seconds
        self.currentTime = absoluteTime

        #if !SKIP && !os(Android)
        nowPlayingManager.updateNowPlaying(elapsedTime: absoluteTime)
        #endif

        if let item = engine.currentItem as? AVPlayerItem, item.status == .readyToPlay {
            let itemDur = item.duration.seconds
            if itemDur > 0 && !itemDur.isNaN && (track.duration <= 0 || abs(itemDur - track.duration) > 2) {
                if let accepted = PlaybackDurationGuard.acceptedObservedDuration(
                    serverDuration: track.duration,
                    observedDuration: itemDur
                ) {
                    self.session?.audioTracks[self.currentTrackIndex].duration = accepted
                    var currentOffset: TimeInterval = 0
                    if let tracks = self.session?.audioTracks {
                        for i in 0..<tracks.count {
                            self.session?.audioTracks[i].startOffset = currentOffset
                            currentOffset += self.session?.audioTracks[i].duration ?? 0
                        }
                        self.duration = currentOffset
                    }
                } else if track.duration > 0 {
                    logger.error("Ignoring implausible player duration \(itemDur)s for track with server duration \(track.duration)s (possible corrupt local file)")
                }
            }
        }
    }

    func handleItemReady(_ item: AVPlayerItem) {
        if let pendingSeek = self.pendingSeekTimeWithinTrack {
            self.pendingSeekTimeWithinTrack = nil
            let seekId = UUID()
            let thisEpoch = self.activeSeekEpoch
            
            if pendingSeek > 0.01 {
                executeSeek(to: pendingSeek, seekId: seekId, wasPlaying: self.isPlaying, epoch: thisEpoch)
            } else {
                if self.activeSeekEpoch == thisEpoch {
                    self.acknowledgedSeekEpoch = thisEpoch
                }
                // Gate on play INTENT, not on the observed transport flag. This
                // is the line the bug hinged on: the transport flag is cleared
                // every time AVPlayer swaps items, and using it here meant a
                // fresh item would never actually start.
                if self.isPlayRequested {
                    self.play()
                }
            }
        } else {
            if self.activeSeekEpoch == self.acknowledgedSeekEpoch {
                // Already in sync
            } else {
                self.acknowledgedSeekEpoch = self.activeSeekEpoch
            }
            if self.isPlayRequested {
                self.play()
            }
        }
    }
    
    func executeSeek(to targetTimeWithinTrack: TimeInterval, seekId: UUID, wasPlaying: Bool, epoch: UInt64? = nil, retryCount: Int = 0) {
        let cmTime = CMTime(seconds: targetTimeWithinTrack, preferredTimescale: 600)
        let targetEpoch = epoch ?? self.activeSeekEpoch
        
        #if !SKIP && !os(Android)
        if let item = engine.currentItem as? AVPlayerItem {
            if item.status == .failed {
                if self.activeSeekEpoch == targetEpoch {
                    self.acknowledgedSeekEpoch = targetEpoch
                }
                return
            }
            if item.seekableTimeRanges.isEmpty {
                if retryCount < 50 {
                    // Enclosing scope is already @MainActor; the Task (and its
                    // deliberate 100ms backoff) inherits the main actor.
                    Task {
                        try? await Task.sleep(nanoseconds: 100_000_000)
                        if self.activeSeekEpoch == targetEpoch {
                            self.executeSeek(to: targetTimeWithinTrack, seekId: seekId, wasPlaying: wasPlaying, epoch: targetEpoch, retryCount: retryCount + 1)
                        }
                    }
                    return
                }
            }
        }
        #endif

        engine.seek(to: cmTime) { [weak self] finished in
            // Load-bearing hop: engine.seek hands this @Sendable completion to
            // AVPlayer, which may invoke it off the main queue; bridge to the
            // main actor here.
            Task { @MainActor in
                guard let self = self else { return }
                guard self.activeSeekEpoch == targetEpoch else { return } // A newer seek transaction was started
                
                if finished {
                    self.acknowledgedSeekEpoch = targetEpoch
                    if wasPlaying { self.play() }
                } else {
                    if retryCount < 50 {
                        Task {
                            try? await Task.sleep(nanoseconds: 100_000_000)
                            if self.activeSeekEpoch == targetEpoch {
                                self.executeSeek(to: targetTimeWithinTrack, seekId: seekId, wasPlaying: wasPlaying, epoch: targetEpoch, retryCount: retryCount + 1)
                            }
                        }
                    } else {
                        self.acknowledgedSeekEpoch = targetEpoch
                        if wasPlaying { self.play() }
                    }
                }
            }
        }
    }

    /// A storage quota / 403 response is not transient: retrying the same
    /// signed URL three times with backoff just makes the player feel stuck
    /// for ~15 s per track. Detect it and surface the error immediately.
    private func isStorageQuotaExceeded(_ error: Error?) -> Bool {
        guard let error else { return false }
        let ns = error as NSError
        var text = ns.localizedDescription + " " + String(describing: ns.userInfo)
        if let underlying = ns.userInfo[NSUnderlyingErrorKey] as? NSError {
            text += " " + underlying.localizedDescription + " " + String(describing: underlying.userInfo)
        }
        let lower = text.lowercased()
        return lower.contains("cap exceeded") ||
            lower.contains("download_cap_exceeded") ||
            lower.contains("status code: 403") ||
            lower.contains("403 forbidden")
    }

    func handlePlaybackFailure(error: Error?) {
        guard let session = session else { return }
        if let error {
            TelemetryService.shared.captureError(error, tags: ["area": "player", "op": "playback"])
        }
        if isStorageQuotaExceeded(error) {
            logger.error("Storage quota exceeded (403) — failing fast instead of retrying the same URL")
            retryCount = 0
            pause()
            acknowledgedSeekEpoch = activeSeekEpoch
            playbackError = error
            TelemetryService.shared.captureMessage(
                "Playback blocked by storage quota",
                level: .warning,
                tags: ["area": "player", "op": "playback"]
            )
            return
        }
        if retryCount < 3 {
            retryCount += 1
            let delay = Double(retryCount) * 1.5
            // Enclosing scope is already @MainActor; the Task (and its
            // deliberate retry backoff) inherits the main actor.
            Task {
                try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                guard self.session?.id == session.id else { return }
                let track = session.audioTracks[self.currentTrackIndex]
                let seekTime = max(0, self.currentTime - track.startOffset)
                self.loadQueue(from: self.currentTrackIndex, seekTimeWithinTrack: seekTime, autoPlay: self.isPlaying)
            }
        } else {
            // Attempt to seamlessly refresh the session from the server to obtain fresh presigned URLs
            Task {
                do {
                    logger.info("Presigned URL or stream failed after 3 retries; refreshing session from server for \(session.libraryItemId)...")
                    guard let refreshed = try await self.requestSessionForPlayback(
                        libraryItemId: session.libraryItemId,
                        episodeId: session.episodeId
                    ) else { return }
                    guard self.session?.id == session.id || self.session?.libraryItemId == session.libraryItemId else { return }

                    self.session = refreshed
                    self.retryCount = 0
                    self.playbackError = nil
                    let trackInfo = self.findTrackIndexAndOffset(for: self.currentTime)
                    self.currentTrackIndex = trackInfo.index
                    self.loadQueue(from: trackInfo.index, seekTimeWithinTrack: trackInfo.offset, autoPlay: self.isPlaying)
                } catch {
                    self.retryCount = 0
                    self.pause()
                    self.acknowledgedSeekEpoch = self.activeSeekEpoch
                    self.playbackError = error
                    TelemetryService.shared.captureError(error, tags: ["area": "player", "op": "session-refresh"])
                }
            }
        }
    }

    func handlePlaybackStalled() {
        guard isPlayRequested else { return }
        isBuffering = true
        // Enclosing scope is already @MainActor; the Task (and its deliberate
        // 3s grace period) inherits the main actor.
        Task {
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            // Re-check intent as well as buffering: a pause issued during the
            // 3s grace period must not be undone by this recovery path.
            if self.isBuffering && self.isPlayRequested {
                if self.engine.currentItem == nil {
                    self.playbackError = NSError(domain: "AudioPlayerServiceErrorDomain", code: -2, userInfo: [NSLocalizedDescriptionKey: "Audio stream stalled completely."])
                    self.pause()
                } else {
                    self.engine.play(rate: self.playbackRate)
                }
            }
        }
    }

    func handleItemDidPlayToEndTime() {
        guard let session = self.session else { return }
        if self.currentTrackIndex >= session.audioTracks.count - 1 {
            // End of book is a legitimate reason to stop: clear the intent so
            // the transient-pause guard in the transport observer does not
            // immediately try to resume.
            self.isPlayRequested = false
            self.isExplicitlyPaused = true
            self.pause()
            self.currentTime = self.duration
            self.syncManager.syncProgressImmediately(getSessionData: { [weak self] in
                return (self?.session, self?.currentTime ?? 0, self?.duration ?? 0)
            }, onSyncComplete: { [weak self] in
                self?.syncWidgetState()
            })
            self.syncWidgetState()

            if AppState.shared.settings.autoDeleteFinishedDownloads {
                // Enclosing scope is already @MainActor; the Task inherits the
                // main actor so deletion stays off the end-of-book critical path.
                Task {
                    try? DownloadService.shared.deleteDownload(bookId: session.libraryItemId)
                    self.logger.info("Auto-deleted finished download for \(session.libraryItemId)")
                }
            }

            // Auto-advance to next queued session if present
            if !self.playbackQueue.isEmpty {
                let nextSession = self.playbackQueue.removeFirst()
                logger.info("Auto-advancing to next queued session: \(nextSession.displayTitle)")
                self.startPlayback(session: nextSession)
            }
        }
    }
}
