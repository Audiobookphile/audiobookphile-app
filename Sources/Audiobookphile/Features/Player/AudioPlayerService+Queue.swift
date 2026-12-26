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
    // MARK: - Queue & Engine Handling
    
    func loadQueue(from index: Int, seekTimeWithinTrack: TimeInterval, autoPlay: Bool = true, epoch: UInt64? = nil) {
        guard let session = session else { return }
        guard index >= 0 && index < session.audioTracks.count else { return }

        self.currentTrackIndex = index
        self.pendingSeekTimeWithinTrack = seekTimeWithinTrack

        #if !SKIP && !os(Android)
        engine.initializePlayer()
        if autoPlay {
            self.isPlayRequested = true
            self.isExplicitlyPaused = false
            self.isPlaying = true
        }
        topUpQueue(from: index)
        #endif
    }

    func topUpQueue(from startIndex: Int? = nil) {
        guard let session = session else { return }
        #if !SKIP && !os(Android)
        var lastIdx = currentTrackIndex - 1
        if let start = startIndex {
            lastIdx = start - 1
        }

        let maxQueuedItems = 3
        while engine.queuedItemsCount < maxQueuedItems {
            let nextIndex = lastIdx + 1
            guard nextIndex < session.audioTracks.count else { break }
            lastIdx = nextIndex

            if let item = makePlayerItem(for: nextIndex) {
                engine.insertItem(item)
            } else {
                logger.error("Failed to create AVPlayerItem for track index \(nextIndex)")
                TelemetryService.shared.captureMessage("Failed to create AVPlayerItem for track index \(nextIndex)", level: .warning, tags: ["area": "player"])
            }
        }
        #endif
    }
    
    func makePlayerItem(for index: Int) -> AVPlayerItem? {
        guard let session = session, index >= 0 && index < session.audioTracks.count else { return nil }
        let track = session.audioTracks[index]
        guard let url = getFullTrackURL(from: track.contentUrl, libraryItemId: session.libraryItemId) else {
            return nil
        }
        
        let options: [String: Any] = [AVURLAssetPreferPreciseDurationAndTimingKey: false]
        let asset = AVURLAsset(url: url, options: options)
        let item = AVPlayerItem(asset: asset)
        item.preferredForwardBufferDuration = 60.0
        #if os(iOS) || os(macOS)
        item.audioTimePitchAlgorithm = .spectral
        #if os(iOS)
        if #available(iOS 15.0, *) {
            item.allowedAudioSpatializationFormats = [.monoAndStereo, .multichannel]
        }
        #endif
        #endif
        return item
    }

    func getFullTrackURL(from trackPath: String, libraryItemId: String? = nil) -> URL? {
        let trimmedPath = trackPath.trimmingCharacters(in: .whitespacesAndNewlines)
        if let bookId = libraryItemId,
           let localURL = DownloadService.shared.getLocalTrackURL(bookId: bookId, trackPath: trimmedPath) {
            return localURL
        }

        var finalURLString = ""
        if trimmedPath.hasPrefix("http") {
            finalURLString = trimmedPath
        } else if trimmedPath.hasPrefix("/") {
            let base = UserDefaults.standard.string(forKey: "abp_serverURL") ?? ""
            finalURLString = base + trimmedPath
        } else {
            return nil
        }
        
        guard var components = URLComponents(string: finalURLString) ?? URLComponents(string: finalURLString.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "") else {
            return nil
        }
        
        // Bearer token as a QUERY PARAMETER, for relative paths only.
        //
        // Absolute URLs are left untouched because the backend's playback API
        // returns presigned absolute URLs that already authorise themselves --
        // appending a bearer token to one would leak a long-lived credential to
        // whatever host signed it. The relative-path branch is the legacy
        // self-hosted-style `/api/stream/...` shape, resolved against
        // `abp_serverURL`, and there is no way to attach a header to an
        // AVPlayerItem: `AVURLAssetHTTPHeaderFieldsKey` is undocumented, and the
        // supported route is an AVAssetResourceLoader, which is a large refactor.
        //
        // The cost of this branch is that the token ends up in the request URL,
        // so it can appear in server access logs and in any URL the player
        // reports. Prefer fixing the stream to return a presigned absolute URL --
        // that makes this branch unreachable -- rather than widening it.
        let token = AppState.shared.token
        if !token.isEmpty && !trimmedPath.hasPrefix("http") {
            var queryItems = components.queryItems ?? []
            if !queryItems.contains(where: { $0.name == "token" }) {
                queryItems.append(URLQueryItem(name: "token", value: token))
            }
            components.queryItems = queryItems
        }
        
        return components.url
    }
}
