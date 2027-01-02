import Foundation

/// Lightweight on-disk snapshot of the last active audiobook session.
///
/// Stored synchronously on play, pause, seek, and app backgrounding so that
/// after a long pause (including iOS terminating the app between drives in a
/// Tesla Model S 2014), the app can immediately restore lock-screen / Bluetooth
/// Now Playing metadata, remember the exact pause time, and claim Play priority
/// over Apple Music or Spotify.
public struct LastPlayedSnapshot: Codable, Equatable, Sendable {
    public let libraryItemId: String
    public let episodeId: String?
    public let title: String
    public let author: String
    public let currentTime: TimeInterval
    public let duration: TimeInterval
    public let playbackRate: Float
    public let pausedAt: Date?

    public init(
        libraryItemId: String,
        episodeId: String?,
        title: String,
        author: String,
        currentTime: TimeInterval,
        duration: TimeInterval,
        playbackRate: Float,
        pausedAt: Date?
    ) {
        self.libraryItemId = libraryItemId
        self.episodeId = episodeId
        self.title = title
        self.author = author
        self.currentTime = currentTime
        self.duration = duration
        self.playbackRate = playbackRate
        self.pausedAt = pausedAt
    }

    public nonisolated static let storageKey = "abp_lastPlayedSnapshot"

    public static func save(_ snapshot: LastPlayedSnapshot, to defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(snapshot) {
            defaults.set(data, forKey: storageKey)
        }
    }

    public static func load(from defaults: UserDefaults = .standard) -> LastPlayedSnapshot? {
        guard let data = defaults.data(forKey: storageKey) else { return nil }
        return try? JSONDecoder().decode(LastPlayedSnapshot.self, from: data)
    }

    public static func clear(from defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: storageKey)
    }
}
