import Foundation

/// Serializes preference writes and coalesces bursts to the latest snapshot.
///
/// `AppState.updateSettings` is called synchronously from SwiftUI controls.
/// Launching an independent fire-and-forget PATCH per change let requests
/// complete out of order on slow networks, so the server could persist an
/// older snapshot after a newer one. This queue keeps at most one request in
/// flight and always follows it with the newest pending state.
@MainActor
final class PreferencesSyncQueue {
    typealias Sender = @Sendable (AppSettings) async throws -> Void

    private let send: Sender
    private var pending: AppSettings?
    private var drainTask: Task<Void, Never>?

    init(send: @escaping Sender) {
        self.send = send
    }

    func enqueue(_ settings: AppSettings) {
        pending = settings
        startDrainIfNeeded()
    }

    /// Awaits any in-flight and queued sends.
    func flush() async {
        while let task = drainTask {
            await task.value
        }
    }

    private func startDrainIfNeeded() {
        guard drainTask == nil, pending != nil else { return }
        drainTask = Task { [weak self] in
            await self?.drain()
        }
    }

    /// Always runs on the main actor. `drainTask` is cleared in the same
    /// synchronous turn that observes an empty queue, so a snapshot enqueued
    /// during the final send cannot be stranded behind a finished task.
    private func drain() async {
        while let next = pending {
            pending = nil
            do {
                try await send(next)
            } catch {
                print("[PreferencesSyncQueue] Failed to update preferences: \(error)")
            }
        }
        drainTask = nil
    }
}
