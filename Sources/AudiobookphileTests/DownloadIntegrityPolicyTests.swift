import XCTest
@testable import Audiobookphile

final class DownloadIntegrityPolicyTests: XCTestCase {

    func testDetectsSapiensTrackFilledWithDarkPsychologyBytes() {
        // Single-track legacy Sapiens download: manifest total 304MB, but
        // track_0 holds a 786.5s Dark Psychology chapter's bytes.
        let verdict = DownloadIntegrityPolicy.evaluate(
            trackCount: 1,
            trackSizes: nil,
            totalSize: 304_738_785,
            localFileSizes: [0: 12_582_912]
        )
        XCTAssertEqual(verdict, .corrupt)
    }

    func testAcceptsIntactLegacySingleTrack() {
        let verdict = DownloadIntegrityPolicy.evaluate(
            trackCount: 1,
            trackSizes: nil,
            totalSize: 304_738_785,
            localFileSizes: [0: 304_738_785]
        )
        XCTAssertEqual(verdict, .intact)
    }

    func testDetectsPerTrackMismatchOnNewDownloads() {
        let verdict = DownloadIntegrityPolicy.evaluate(
            trackCount: 3,
            trackSizes: [100, 200, 300],
            totalSize: 600,
            localFileSizes: [0: 100, 1: 999, 2: 300]
        )
        XCTAssertEqual(verdict, .corrupt)
    }

    func testMissingTrackFileIsCorrupt() {
        let verdict = DownloadIntegrityPolicy.evaluate(
            trackCount: 3,
            trackSizes: [100, 200, 300],
            totalSize: 600,
            localFileSizes: [0: 100, 1: 200]
        )
        XCTAssertEqual(verdict, .corrupt)
    }

    func testLegacyMultiTrackRefreshesWithoutBreakingOfflinePlayback() {
        let verdict = DownloadIntegrityPolicy.evaluate(
            trackCount: 29,
            trackSizes: nil,
            totalSize: 20_000_000,
            localFileSizes: [0: 300_000]
        )
        XCTAssertEqual(verdict, .legacyNeedsManifest(trustWhileRefreshing: true))
    }

    func testLegacySingleTrackWithoutTotalStreamsWhileRefreshing() {
        let verdict = DownloadIntegrityPolicy.evaluate(
            trackCount: 1,
            trackSizes: nil,
            totalSize: 0,
            localFileSizes: [0: 12_582_912]
        )
        XCTAssertEqual(verdict, .legacyNeedsManifest(trustWhileRefreshing: false))
    }
}
