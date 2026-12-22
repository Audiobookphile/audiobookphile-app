import Foundation

/// Decides whether a completed download still matches the bytes its manifest
/// promised. Kept pure so the Sapiens/Dark-Psychology corruption case is
/// asserted by unit tests rather than only after a user hears the wrong book.
enum DownloadIntegrityVerdict: Equatable {
    case intact
    case corrupt
    /// Older downloads did not store per-track sizes. The manifest is refreshed;
    /// `trustWhileRefreshing` is true only for multi-track legacy entries where
    /// we keep offline playback working until the refresh completes.
    case legacyNeedsManifest(trustWhileRefreshing: Bool)
}

enum DownloadIntegrityPolicy {

    /// - Parameters:
    ///   - trackCount: number of audio tracks in the download manifest.
    ///   - trackSizes: expected bytes per track (new downloads), or nil/empty
    ///     for downloads written by older builds.
    ///   - totalSize: expected total bytes of the book.
    ///   - localFileSizes: actual bytes on disk keyed by track index.
    static func evaluate(
        trackCount: Int,
        trackSizes: [Int64]?,
        totalSize: Int64,
        localFileSizes: [Int: Int64]
    ) -> DownloadIntegrityVerdict {
        guard trackCount > 0 else { return .corrupt }

        if let sizes = trackSizes, !sizes.isEmpty {
            guard sizes.count == trackCount else { return .corrupt }
            for (index, expected) in sizes.enumerated() where expected > 0 {
                guard let actual = localFileSizes[index] else { return .corrupt }
                if actual != expected { return .corrupt }
            }
            if sizes.allSatisfy({ $0 <= 0 }) && localFileSizes.isEmpty {
                return .corrupt
            }
            return .intact
        }

        if trackCount == 1, totalSize > 0 {
            guard let actual = localFileSizes[0] else { return .corrupt }
            return actual == totalSize ? .intact : .corrupt
        }

        // A single-track entry with no saved total cannot be byte-checked; make
        // the player stream from storage while the manifest refresh repairs it.
        if trackCount == 1 {
            return .legacyNeedsManifest(trustWhileRefreshing: false)
        }
        return .legacyNeedsManifest(trustWhileRefreshing: true)
    }
}
