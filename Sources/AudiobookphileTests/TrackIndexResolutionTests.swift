#if !SKIP
import Foundation
import Testing
@testable import Audiobookphile

/// Pins the track-resolution contract documented as invariant #2 on
/// `AudioPlayerService`: "Track indexing MUST evaluate the final track
/// inclusively (`targetTime <= trackEnd`) to prevent 100% end-of-book drops."
///
/// The rule now lives in `AudioPlayerService+Transport.swift` after the
/// 1188-line service was split into per-concern extensions; these assertions
/// keep the boundary behaviour observable from outside that file.
@MainActor
@Suite("Track index resolution")
struct TrackIndexResolutionTests {

    private func makeSession(trackDurations: [Double]) -> PlaybackSession {
        var offset: Double = 0
        let tracks: [AudioTrack] = trackDurations.enumerated().map { index, duration in
            defer { offset += duration }
            return AudioTrack(
                index: index,
                startOffset: offset,
                duration: duration,
                title: "Part \(index + 1)",
                contentUrl: "https://example.com/\(index + 1).mp3",
                mimeType: "audio/mp3",
                codec: "mp3"
            )
        }
        return PlaybackSession(
            id: "track-index-session",
            userId: "test-user",
            libraryId: "lib-1",
            libraryItemId: "item-1",
            episodeId: nil,
            displayTitle: "Partitioned Session",
            displayAuthor: "Test Author",
            coverPath: nil,
            duration: trackDurations.reduce(0, +),
            playMethod: 0,
            mediaPlayer: "AVQueuePlayer",
            mediaType: "book",
            audioTracks: tracks,
            chapters: [],
            manifestUrl: nil,
            missingTrackCount: 0,
            currentTime: 0,
            playbackRate: 1.0,
            startedAt: Date(),
            updatedAt: Date()
        )
    }

    private func resolve(_ targetTime: Double, tracks: [Double]) -> (index: Int, offset: Double) {
        let service = AudioPlayerService.shared
        service.session = makeSession(trackDurations: tracks)
        defer { service.session = nil }
        return service.findTrackIndexAndOffset(for: targetTime)
    }

    @Test("Boundaries between tracks belong to the following track, not the previous one")
    func interiorBoundaryGoesToNextTrack() {
        // 0–500 | 500–1000. 500 is the first sample of track 1.
        let resolved = resolve(500, tracks: [500, 500])
        #expect(resolved.index == 1)
        #expect(resolved.offset == 0)
    }

    @Test("The very end of the final track stays inside the final track")
    func endOfBookIsInclusive() {
        let resolved = resolve(1000, tracks: [500, 500])
        #expect(resolved.index == 1)
        #expect(resolved.offset == 500)
    }

    @Test("Targets beyond the book clamp to the final track's end")
    func beyondEndClamps() {
        let resolved = resolve(9999, tracks: [500, 500])
        #expect(resolved.index == 1)
        #expect(resolved.offset == 500)
    }

    @Test("Negative targets clamp to the first track's start")
    func belowStartClamps() {
        let resolved = resolve(-42, tracks: [500, 500])
        #expect(resolved.index == 0)
        #expect(resolved.offset == 0)
    }

    @Test("A mid-track target returns the offset within that track")
    func midTrackOffset() {
        let resolved = resolve(750, tracks: [500, 500])
        #expect(resolved.index == 1)
        #expect(resolved.offset == 250)
    }

    @Test("A single-track book always resolves to track 0")
    func singleTrackBook() {
        let resolved = resolve(120, tracks: [600])
        #expect(resolved.index == 0)
        #expect(resolved.offset == 120)
    }

    @Test("With no loaded session, resolution degrades to (0, 0) instead of crashing")
    func noSessionIsSafe() {
        let service = AudioPlayerService.shared
        service.session = nil
        let resolved = service.findTrackIndexAndOffset(for: 300)
        #expect(resolved.index == 0)
        #expect(resolved.offset == 0)
    }
}
#endif
