#if !SKIP
import Foundation
import Testing
@testable import Audiobookphile

private struct RecordedCacheWrite: Sendable, Equatable {
    let key: String
    let value: Int
}

@MainActor
@Suite("Cache snapshot writer")
struct CacheSnapshotWriterTests {

    private actor GatedRecorder {
        private var entries: [RecordedCacheWrite] = []
        private var activeCount = 0
        private var maxActive = 0
        private var firstStarted: CheckedContinuation<Void, Never>?
        private var releaseFirstContinuation: CheckedContinuation<Void, Never>?

        func save(_ value: Int, forKey key: String) async {
            activeCount += 1
            maxActive = max(maxActive, activeCount)
            entries.append(RecordedCacheWrite(key: key, value: value))
            if entries.count == 1 {
                firstStarted?.resume()
                firstStarted = nil
                await withCheckedContinuation { continuation in
                    releaseFirstContinuation = continuation
                }
            }
            activeCount -= 1
        }

        func waitForFirstStart() async {
            if !entries.isEmpty { return }
            await withCheckedContinuation { continuation in
                firstStarted = continuation
            }
        }

        func releaseFirst() {
            releaseFirstContinuation?.resume()
            releaseFirstContinuation = nil
        }

        func recordedEntries() -> [(key: String, value: Int)] {
            entries.map { ($0.key, $0.value) }
        }

        func peakConcurrency() -> Int {
            maxActive
        }
    }

    private actor SimpleRecorder {
        private var entries: [(key: String, value: Int)] = []

        func save(_ value: Int, forKey key: String) {
            entries.append((key, value))
        }

        func recordedEntries() -> [(key: String, value: Int)] {
            entries
        }
    }

    @Test func serializesWritesAndCoalescesPerKeyWhileInFlight() async {
        let recorder = GatedRecorder()
        let writer = CacheSnapshotWriter<Int> { value, key in
            await recorder.save(value, forKey: key)
        }

        writer.submit(1, forKey: "preferences")
        await recorder.waitForFirstStart()

        writer.submit(2, forKey: "preferences")
        writer.submit(3, forKey: "preferences")
        await recorder.releaseFirst()
        await writer.flush()

        let entries = await recorder.recordedEntries()
        let peak = await recorder.peakConcurrency()
        #expect(entries.map { $0.key } == ["preferences", "preferences"])
        #expect(entries.map { $0.value } == [1, 3])
        #expect(peak == 1)
    }

    @Test func synchronousBurstCoalescesToNewestValuePerKey() async {
        let recorder = SimpleRecorder()
        let writer = CacheSnapshotWriter<Int> { value, key in
            await recorder.save(value, forKey: key)
        }

        writer.submit(1, forKey: "preferences")
        writer.submit(2, forKey: "preferences")
        writer.submit(10, forKey: "user")
        writer.submit(3, forKey: "preferences")
        await writer.flush()

        let entries = await recorder.recordedEntries()
        #expect(entries.map { $0.key } == ["preferences", "user"])
        #expect(entries.map { $0.value } == [3, 10])
    }

    @Test func discardPendingDropsQueuedSnapshotsButKeepsInFlightWrite() async {
        let recorder = GatedRecorder()
        let writer = CacheSnapshotWriter<Int> { value, key in
            await recorder.save(value, forKey: key)
        }

        writer.submit(1, forKey: "preferences")
        await recorder.waitForFirstStart()

        writer.submit(2, forKey: "preferences")
        writer.submit(3, forKey: "user")
        writer.discardPending()
        await recorder.releaseFirst()
        await writer.flush()

        let entries = await recorder.recordedEntries()
        #expect(entries.map { $0.key } == ["preferences"])
        #expect(entries.map { $0.value } == [1])
    }

    @Test func hydrationRevisionRejectsSnapshotsAfterLocalEdit() {
        var revision = HydrationRevision()
        let inFlightSnapshot = revision.value

        #expect(revision.accepts(snapshot: inFlightSnapshot))
        revision.invalidate()
        #expect(!revision.accepts(snapshot: inFlightSnapshot))
        #expect(revision.accepts(snapshot: revision.value))
    }
}
#endif
