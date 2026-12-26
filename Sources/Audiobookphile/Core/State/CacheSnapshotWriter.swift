import Foundation

/// Serializes cache snapshot writes and coalesces bursts per key to the newest
/// value.
///
/// `AppState` used to launch an independent fire-and-forget `Task` for every
/// persisted snapshot. Those tasks have no ordering guarantee, so an older
/// preferences/user snapshot could land after a newer one and regress the
/// next cold start. This writer keeps one drain loop, replaces any queued
/// value for the same key with the newest snapshot, and writes keys in the
/// order they were first queued.
@MainActor
final class CacheSnapshotWriter<Value: Sendable> {
    typealias Save = @Sendable (Value, String) async -> Void

    private let save: Save
    private var pending: [String: Value] = [:]
    private var order: [String] = []
    private var drainTask: Task<Void, Never>?

    init(save: @escaping Save) {
        self.save = save
    }

    func submit(_ value: Value, forKey key: String) {
        if pending[key] == nil {
            order.append(key)
        }
        pending[key] = value
        startDrainIfNeeded()
    }

    /// Drops snapshots that have not started writing yet. Used on logout so
    /// queued user/preferences snapshots cannot be re-written after the cache
    /// is cleared.
    func discardPending() {
        pending.removeAll()
        order.removeAll()
    }

    /// Awaits all in-flight and queued writes.
    func flush() async {
        while let task = drainTask {
            await task.value
        }
    }

    private func startDrainIfNeeded() {
        guard drainTask == nil, !order.isEmpty else { return }
        drainTask = Task { [weak self] in
            await self?.drain()
        }
    }

    /// Runs on the main actor. `drainTask` is cleared synchronously once the
    /// queue is empty, so a snapshot submitted during the final write cannot
    /// be stranded behind a finished task.
    private func drain() async {
        while !order.isEmpty {
            let key = order.removeFirst()
            guard let value = pending.removeValue(forKey: key) else { continue }
            await save(value, key)
        }
        drainTask = nil
    }
}

/// Revision guard for preference hydration: a fetched snapshot is applied only
/// when no local edit landed while the request was in flight.
struct HydrationRevision {
    private(set) var value = 0

    mutating func invalidate() {
        value &+= 1
    }

    func accepts(snapshot: Int) -> Bool {
        snapshot == value
    }
}
