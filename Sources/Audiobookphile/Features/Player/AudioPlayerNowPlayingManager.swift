import Foundation
import Observation

#if !SKIP && !os(Android)
import MediaPlayer
#endif

@Observable
@MainActor
public class AudioPlayerNowPlayingManager {
    public init() {}
    
    #if !SKIP && !os(Android)
    private var remoteCommandTargetsSetup = false

    public func setupNowPlayingInfo(
        title: String,
        author: String,
        duration: TimeInterval,
        currentTime: TimeInterval,
        playbackRate: Float,
        isPlaying: Bool = true
    ) {
        var nowPlayingInfo = [String: Any]()
        nowPlayingInfo[MPMediaItemPropertyTitle] = title
        nowPlayingInfo[MPMediaItemPropertyArtist] = author
        nowPlayingInfo[MPMediaItemPropertyAlbumTitle] = title
        nowPlayingInfo[MPMediaItemPropertyPlaybackDuration] = duration
        nowPlayingInfo[MPNowPlayingInfoPropertyElapsedPlaybackTime] = currentTime
        nowPlayingInfo[MPNowPlayingInfoPropertyPlaybackRate] = isPlaying ? playbackRate : 0.0
        nowPlayingInfo[MPNowPlayingInfoPropertyDefaultPlaybackRate] = playbackRate > 0 ? playbackRate : 1.0
        nowPlayingInfo[MPNowPlayingInfoPropertyMediaType] = MPNowPlayingInfoMediaType.audio.rawValue

        let center = MPNowPlayingInfoCenter.default()
        center.nowPlayingInfo = nowPlayingInfo
        center.playbackState = isPlaying ? .playing : .paused
    }

    public func updateNowPlaying(rate: Float? = nil, elapsedTime: TimeInterval? = nil) {
        let center = MPNowPlayingInfoCenter.default()
        var info = center.nowPlayingInfo ?? [String: Any]()
        if let rate = rate {
            info[MPNowPlayingInfoPropertyPlaybackRate] = rate
            center.playbackState = rate > 0 ? .playing : .paused
        }
        if let elapsed = elapsedTime {
            info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = elapsed
        }
        center.nowPlayingInfo = info
    }

    public struct RemoteCommandHandlers {
        public let onPlay: @MainActor () -> Void
        public let onPause: @MainActor () -> Void
        public let onTogglePlayPause: @MainActor () -> Void
        public let onSkipForward: @MainActor (TimeInterval) -> Void
        public let onSkipBackward: @MainActor (TimeInterval) -> Void
        public let onSeek: @MainActor (TimeInterval) -> Void

        public init(
            onPlay: @escaping @MainActor () -> Void,
            onPause: @escaping @MainActor () -> Void,
            onTogglePlayPause: @escaping @MainActor () -> Void,
            onSkipForward: @escaping @MainActor (TimeInterval) -> Void,
            onSkipBackward: @escaping @MainActor (TimeInterval) -> Void,
            onSeek: @escaping @MainActor (TimeInterval) -> Void
        ) {
            self.onPlay = onPlay
            self.onPause = onPause
            self.onTogglePlayPause = onTogglePlayPause
            self.onSkipForward = onSkipForward
            self.onSkipBackward = onSkipBackward
            self.onSeek = onSeek
        }
    }

    public func setupRemoteCommandCenter(handlers: RemoteCommandHandlers) {
        if remoteCommandTargetsSetup { return }
        remoteCommandTargetsSetup = true

        let commandCenter = MPRemoteCommandCenter.shared()

        commandCenter.playCommand.isEnabled = true
        commandCenter.playCommand.addTarget { _ in
            Task { @MainActor in handlers.onPlay() }
            return .success
        }

        commandCenter.pauseCommand.isEnabled = true
        commandCenter.pauseCommand.addTarget { _ in
            Task { @MainActor in handlers.onPause() }
            return .success
        }

        commandCenter.stopCommand.isEnabled = true
        commandCenter.stopCommand.addTarget { _ in
            Task { @MainActor in handlers.onPause() }
            return .success
        }

        // Essential for older Bluetooth AVRCP 1.3/1.4 head units (such as
        // Tesla Model S 2014 MCU1) that emit a single play/pause toggle.
        commandCenter.togglePlayPauseCommand.isEnabled = true
        commandCenter.togglePlayPauseCommand.addTarget { _ in
            Task { @MainActor in handlers.onTogglePlayPause() }
            return .success
        }

        commandCenter.skipForwardCommand.isEnabled = true
        commandCenter.skipForwardCommand.preferredIntervals = [30]
        commandCenter.skipForwardCommand.addTarget { _ in
            Task { @MainActor in handlers.onSkipForward(30) }
            return .success
        }

        commandCenter.skipBackwardCommand.isEnabled = true
        commandCenter.skipBackwardCommand.preferredIntervals = [10]
        commandCenter.skipBackwardCommand.addTarget { _ in
            Task { @MainActor in handlers.onSkipBackward(10) }
            return .success
        }

        // Steering-wheel next/previous buttons on Tesla Model S 2014 send
        // AVRCP track skip commands; map them to 30s/10s audiobook jumps.
        commandCenter.nextTrackCommand.isEnabled = true
        commandCenter.nextTrackCommand.addTarget { _ in
            Task { @MainActor in handlers.onSkipForward(30) }
            return .success
        }

        commandCenter.previousTrackCommand.isEnabled = true
        commandCenter.previousTrackCommand.addTarget { _ in
            Task { @MainActor in handlers.onSkipBackward(10) }
            return .success
        }

        commandCenter.changePlaybackPositionCommand.isEnabled = true
        commandCenter.changePlaybackPositionCommand.addTarget { event in
            guard let positionEvent = event as? MPChangePlaybackPositionCommandEvent else {
                return .commandFailed
            }
            Task { @MainActor in handlers.onSeek(positionEvent.positionTime) }
            return .success
        }
    }
    #endif
}
