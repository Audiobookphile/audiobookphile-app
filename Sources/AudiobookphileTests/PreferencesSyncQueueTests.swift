#if !SKIP
import Foundation
import Testing
@testable import Audiobookphile

@MainActor
@Suite("Preferences sync queue")
struct PreferencesSyncQueueTests {

    private actor GatedRecorder {
        private var values: [Int] = []
        private var firstStarted: CheckedContinuation<Void, Never>?
        private var releaseFirstContinuation: CheckedContinuation<Void, Never>?

        func send(_ settings: AppSettings) async {
            values.append(settings.jumpForwardTime)
            if values.count == 1 {
                firstStarted?.resume()
                firstStarted = nil
                await withCheckedContinuation { continuation in
                    releaseFirstContinuation = continuation
                }
            }
        }

        func waitForFirstStart() async {
            if !values.isEmpty { return }
            await withCheckedContinuation { continuation in
                firstStarted = continuation
            }
        }

        func releaseFirst() {
            releaseFirstContinuation?.resume()
            releaseFirstContinuation = nil
        }

        func recordedValues() -> [Int] { values }
    }

    private actor SimpleRecorder {
        private var values: [Int] = []

        func send(_ settings: AppSettings) {
            values.append(settings.jumpForwardTime)
        }

        func recordedValues() -> [Int] { values }
    }

    private func settings(jumpForward: Int) -> AppSettings {
        var settings = AppSettings()
        settings.jumpForwardTime = jumpForward
        return settings
    }

    @Test func serializesInFlightUpdateAndCoalescesPendingBursts() async {
        let recorder = GatedRecorder()
        let queue = PreferencesSyncQueue { settings in
            await recorder.send(settings)
        }

        queue.enqueue(settings(jumpForward: 1))
        await recorder.waitForFirstStart()

        queue.enqueue(settings(jumpForward: 2))
        queue.enqueue(settings(jumpForward: 3))
        await recorder.releaseFirst()
        await queue.flush()

        let values = await recorder.recordedValues()
        #expect(values == [1, 3])
    }

    @Test func synchronousBurstBeforeFirstDrainCoalescesToLatest() async {
        let recorder = SimpleRecorder()
        let queue = PreferencesSyncQueue { settings in
            await recorder.send(settings)
        }

        queue.enqueue(settings(jumpForward: 1))
        queue.enqueue(settings(jumpForward: 2))
        queue.enqueue(settings(jumpForward: 3))
        await queue.flush()

        let values = await recorder.recordedValues()
        #expect(values == [3])
    }
}
#endif
