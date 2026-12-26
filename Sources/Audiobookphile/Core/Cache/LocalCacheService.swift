import Foundation

/// A small process-wide memory cache that backs the synchronous cold-start
/// path of `LocalCacheService`. Guarded by a lock because it is read from the
/// main actor (synchronous preload) and written from the cache actor.
final class CacheMemoryBox: @unchecked Sendable {
    private let lock = NSLock()
    private var entries: [String: Any] = [:]
    private var order: [String] = []
    /// Bound the in-memory tier so long sessions with many libraries/sorts/
    /// book details can't grow it without limit.
    private let maxEntries: Int

    init(maxEntries: Int = 128) {
        self.maxEntries = max(1, maxEntries)
    }

    func get<T>(_ key: String) -> T? {
        lock.lock()
        defer { lock.unlock() }
        guard let value = entries[key] as? T else { return nil }
        touch(key)
        return value
    }

    func set(_ key: String, _ value: Any) {
        lock.lock()
        defer { lock.unlock() }
        if entries[key] != nil {
            order.removeAll { $0 == key }
        }
        entries[key] = value
        order.append(key)
        while order.count > maxEntries {
            let oldest = order.removeFirst()
            entries.removeValue(forKey: oldest)
        }
    }

    func remove(_ key: String) {
        lock.lock()
        defer { lock.unlock() }
        entries.removeValue(forKey: key)
        order.removeAll { $0 == key }
    }

    func removeAll() {
        lock.lock()
        defer { lock.unlock() }
        entries.removeAll()
        order.removeAll()
    }

    /// Moves `key` to the most-recently-used end so eviction is LRU rather
    /// than FIFO: a hot cover/preferences snapshot read on every launch stays
    /// resident while cold library slices are the ones dropped.
    private func touch(_ key: String) {
        guard let index = order.firstIndex(of: key) else { return }
        order.remove(at: index)
        order.append(key)
    }
}

/// A reusable cross-platform service for reading and writing Codable models to disk asynchronously.
public actor LocalCacheService {
    public static let shared = LocalCacheService()

    private nonisolated var fileManager: FileManager { FileManager.default }
    private nonisolated let cacheDirectory: URL
    private nonisolated let memory = CacheMemoryBox()

    private init() {
        let fm = FileManager.default
        let dir: URL
        if let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first {
            dir = docs.appendingPathComponent("AppCache", isDirectory: true)
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
            // Library snapshots are rebuildable cache data: keep them out of
            // iCloud/iTunes backups while still surviving OS cache purges.
            var dirURL = dir
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? dirURL.setResourceValues(values)
        } else {
            dir = URL(fileURLWithPath: NSTemporaryDirectory())
        }
        cacheDirectory = dir
        // Background hygiene: prune snapshots that are old or beyond the
        // retention budget so the cache never grows without bound.
        Task.detached(priority: .utility) {
            LocalCacheService.pruneStaleEntries(in: dir)
        }
    }

    private nonisolated static func pruneStaleEntries(in directory: URL) {
        let fm = FileManager.default
        let keys: [URLResourceKey] = [.contentModificationDateKey]
        guard let files = try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: keys) else { return }
        let now = Date()
        let maxAge: TimeInterval = 30 * 24 * 60 * 60
        var kept: [(url: URL, modified: Date)] = []
        for url in files {
            guard url.pathExtension == "json" else { continue }
            let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            if now.timeIntervalSince(modified) > maxAge {
                try? fm.removeItem(at: url)
            } else {
                kept.append((url, modified))
            }
        }
        let maxEntries = 400
        if kept.count > maxEntries {
            kept.sort { $0.modified < $1.modified }
            for entry in kept.prefix(kept.count - maxEntries) {
                try? fm.removeItem(at: entry.url)
            }
        }
    }

    private nonisolated func fileURL(forKey key: String) -> URL {
        cacheDirectory.appendingPathComponent("\(key).json")
    }

    public func save<T: Codable>(_ object: T, forKey key: String) {
        let url = fileURL(forKey: key)
        do {
            let data = try JSONEncoder().encode(object)
            try data.write(to: url, options: .atomic)
            memory.set(key, object)
        } catch {
            print("[LocalCacheService] Failed to save cache for key \(key): \(error)")
        }
    }

    public func load<T: Codable>(forKey key: String, as type: T.Type) -> T? {
        if let cached: T = memory.get(key) {
            return cached
        }

        let url = fileURL(forKey: key)
        guard fileManager.fileExists(atPath: url.path) else { return nil }

        do {
            let data = try Data(contentsOf: url)
            let decoded = try JSONDecoder().decode(T.self, from: data)
            memory.set(key, decoded)
            return decoded
        } catch {
            print("[LocalCacheService] Failed to load cache for key \(key): \(error)")
            return nil
        }
    }

    /// Blocking read used for the cold-start first frame. The cache files are
    /// small JSON snapshots (tens of KB) and the decoded value is memoized in
    /// `memory`, so the second view model that asks for the same key pays
    /// nothing. Never use this on a hot path.
    public nonisolated func loadSync<T: Codable>(forKey key: String, as type: T.Type) -> T? {
        if let cached: T = memory.get(key) {
            return cached
        }

        let url = fileURL(forKey: key)
        guard fileManager.fileExists(atPath: url.path) else { return nil }

        do {
            let data = try Data(contentsOf: url)
            let decoded = try JSONDecoder().decode(T.self, from: data)
            memory.set(key, decoded)
            return decoded
        } catch {
            print("[LocalCacheService] Failed to load cache for key \(key): \(error)")
            return nil
        }
    }

    public func clear(forKey key: String) {
        memory.remove(key)
        let url = fileURL(forKey: key)
        try? fileManager.removeItem(at: url)
    }

    /// Removes every cached snapshot (used on logout so one account's library
    /// can never be painted for the next one).
    public func clearAll() {
        memory.removeAll()
        guard let contents = try? fileManager.contentsOfDirectory(at: cacheDirectory, includingPropertiesForKeys: nil) else {
            return
        }
        for url in contents {
            try? fileManager.removeItem(at: url)
        }
    }
}
