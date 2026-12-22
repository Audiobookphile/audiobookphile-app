//
//  DownloadsView.swift
//  Audiobookphile
//
//  Downloads management view with Liquid Glass design.
//  Compatible with Swift 6.3 and Skip.
//

import SwiftUI
import Foundation
import Observation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public enum DownloadStatus: Int, Codable {
    case pending = 0
    case downloading = 1
    case paused = 2
    case completed = 3
    case failed = 4
}

public struct Download: Identifiable, Codable {
    public var id: String { libraryItemId }
    public let libraryItemId: String
    public let title: String
    public let author: String
    public var progress: Double
    public var totalSize: Int64
    public var status: DownloadStatus
    public var audioTracks: [String]
    /// Expected byte size of every track, in the same order as `audioTracks`.
    /// Optional so a downloads.json written by an older build still decodes;
    /// a nil/empty list marks a legacy download whose files were not size-checked.
    public var trackSizes: [Int64]?
    public var duration: Double?

    public init(libraryItemId: String, title: String, author: String, progress: Double, totalSize: Int64, status: DownloadStatus, audioTracks: [String] = [], trackSizes: [Int64]? = nil, duration: Double? = nil) {
        self.libraryItemId = libraryItemId
        self.title = title
        self.author = author
        self.progress = progress
        self.totalSize = totalSize
        self.status = status
        self.audioTracks = audioTracks
        self.trackSizes = trackSizes
        self.duration = duration
    }
}

@Observable
@MainActor
public class DownloadService: NSObject, URLSessionDownloadDelegate {
    public static let shared = DownloadService()

    public var downloads: [Download] = []
    public var activeDownloads: [String: Double] = [:]
    public var downloadQueue: [String] = []

    private var activeBookId: String?
    private var activeTrackIndex: Int = 0
    private var activeDownloadTask: URLSessionDownloadTask?

    /// Which book/track a URLSession download task belongs to, keyed by task
    /// identifier. Delegate callbacks used to read `activeBookId` / `activeTrackIndex`
    /// at completion time: if the user cancelled a download and started another
    /// book, the cancelled task's bytes could be written into the NEW book's
    /// folder (track_0.m4a of book A under book B) — exactly the "pressed Sapiens,
    /// heard another book" failure. Never infer ownership at callback time.
    private struct DownloadTaskContext {
        let bookId: String
        let trackIndex: Int
    }
    private var taskContexts: [Int: DownloadTaskContext] = [:]

    private var trackPathsMap: [String: [String]] = [:]
    private var trackSizes: [String: [Int64]] = [:]

    private let fm = FileManager.default
    @ObservationIgnored
    private lazy var urlSession: URLSession = {
        let config = URLSessionConfiguration.background(withIdentifier: "com.audiobookphile.downloads")
        config.isDiscretionary = false
        config.sessionSendsLaunchEvents = true
        return URLSession(configuration: config, delegate: self, delegateQueue: nil)
    }()

    private var downloadsDirectory: URL {
        let paths = fm.urls(for: .documentDirectory, in: .userDomainMask)
        return paths[0].appendingPathComponent("Downloads", isDirectory: true)
    }

    private override init() {
        super.init()
        createDownloadsDirectory()
        loadDownloads()
    }

    private func createDownloadsDirectory() {
        try? fm.createDirectory(at: downloadsDirectory, withIntermediateDirectories: true)
    }

    public func downloadBook(_ book: Book) async {
        await downloadBook(libraryItemId: book.id, title: book.title)
    }

    /// Download by id — lets playback start an auto-download without a full
    /// `Book` object (the manifest carries title/author/duration).
    public func downloadBook(libraryItemId: String, title: String = "") async {
        let displayName = title.isEmpty ? libraryItemId : title
        if AppState.shared.settings.downloadPolicy == .wifiOnly && NetworkMonitor.shared.isMetered {
            print("[Download] Blocked: Download on cellular is disabled (policy: wifiOnly)")
            return
        }
        if AppState.shared.settings.downloadPolicy == .never {
            print("[Download] Blocked: Downloads are disabled by policy")
            return
        }
        if downloads.contains(where: { $0.libraryItemId == libraryItemId && $0.status == .completed }) {
            return
        }
        if downloadQueue.contains(libraryItemId) || activeBookId == libraryItemId {
            return
        }

        do {
            print("[Download] Requesting download manifest for: \(displayName)")
            let manifest = try await AudiobookphileAPI.shared.getDownloadManifest(libraryItemId: libraryItemId)
            let tracks = manifest.tracks
            guard !tracks.isEmpty else {
                print("[Download] Error: no audio tracks found for \(displayName)")
                return
            }

            let trackPaths = tracks.map { $0.url }
            let expectedSizes = tracks.map { $0.size }

            let download = Download(
                libraryItemId: libraryItemId,
                title: manifest.title,
                author: manifest.author,
                progress: 0.0,
                totalSize: manifest.totalSize,
                status: .pending,
                audioTracks: trackPaths,
                trackSizes: expectedSizes,
                duration: manifest.duration
            )

            if let index = downloads.firstIndex(where: { $0.libraryItemId == libraryItemId }) {
                downloads[index] = download
            } else {
                downloads.append(download)
            }

            saveDownloadsIndex()

            downloadQueue.append(libraryItemId)
            trackPathsMap[libraryItemId] = trackPaths

            processQueue()
        } catch {
            print("[Download] Failed to start download for \(displayName): \(error)")
        }
    }

    public func cancelDownload(bookId: String) {
        if activeBookId == bookId {
            if let task = activeDownloadTask {
                taskContexts.removeValue(forKey: task.taskIdentifier)
            }
            activeDownloadTask?.cancel()
            activeDownloadTask = nil
            activeBookId = nil
        }

        // Remove any resume data
        let fileURL = downloadsDirectory.appendingPathComponent("\(bookId)_resume.dat")
        try? fm.removeItem(at: fileURL)

        downloadQueue.removeAll { $0 == bookId }
        downloads.removeAll { $0.libraryItemId == bookId }
        activeDownloads.removeValue(forKey: bookId)

        saveDownloadsIndex()
        processQueue()
    }

    public func pauseDownload(bookId: String) {
        guard activeBookId == bookId, let task = activeDownloadTask else { return }
        taskContexts.removeValue(forKey: task.taskIdentifier)

        task.cancel { [weak self] resumeDataOrNil in
            guard let self = self else { return }
            Task { @MainActor in
                if let resumeData = resumeDataOrNil {
                    let fileURL = self.downloadsDirectory.appendingPathComponent("\(bookId)_resume.dat")
                    try? resumeData.write(to: fileURL)
                }

                if let index = self.downloads.firstIndex(where: { $0.libraryItemId == bookId }) {
                    self.downloads[index].status = .paused
                }
                self.activeDownloads.removeValue(forKey: bookId)
                self.activeDownloadTask = nil
                self.activeBookId = nil
                self.saveDownloadsIndex()
                self.processQueue()
            }
        }
    }

    public func resumeDownload(bookId: String) {
        if activeBookId == bookId { return }

        if let index = downloads.firstIndex(where: { $0.libraryItemId == bookId }) {
            downloads[index].status = .pending
        }

        downloadQueue.removeAll { $0 == bookId }
        downloadQueue.insert(bookId, at: 0)

        saveDownloadsIndex()

        if activeBookId == nil {
            processQueue()
        }
    }

    public func deleteDownload(bookId: String) throws {
        cancelDownload(bookId: bookId)

        let bookDir = downloadsDirectory.appendingPathComponent(bookId)
        try? fm.removeItem(at: bookDir)

        downloads.removeAll { $0.libraryItemId == bookId }
        saveDownloadsIndex()
    }

    public var totalDownloadedBytes: Int64 {
        downloads
            .filter { $0.status == .completed }
            .reduce(0) { $0 + $1.totalSize }
    }

    public func deleteAllCompletedDownloads() {
        let completed = downloads.filter { $0.status == .completed }
        for download in completed {
            try? deleteDownload(bookId: download.libraryItemId)
        }
    }

    private func processQueue() {
        guard activeBookId == nil, !downloadQueue.isEmpty else { return }

        let nextBookId = downloadQueue.removeFirst()
        activeBookId = nextBookId
        activeTrackIndex = 0

        if let paths = trackPathsMap[nextBookId] {
            trackSizes[nextBookId] = Array(repeating: 0, count: paths.count)
            downloadNextTrack()
        } else if let index = downloads.firstIndex(where: { $0.libraryItemId == nextBookId }) {
            let paths = downloads[index].audioTracks
            if !paths.isEmpty {
                trackPathsMap[nextBookId] = paths
                trackSizes[nextBookId] = Array(repeating: 0, count: paths.count)
                downloadNextTrack()
            } else {
                print("[Download] Missing tracks for book \(nextBookId)")
                activeBookId = nil
                processQueue()
            }
        }
    }

    private func downloadNextTrack() {
        guard let bookId = activeBookId,
              let paths = trackPathsMap[bookId],
              activeTrackIndex < paths.count else {
            return
        }

        let trackPath = paths[activeTrackIndex]
        let expectedTrackIndex = activeTrackIndex
        let baseURL = AppState.shared.serverURL
        
        Task { @MainActor in
            await AppState.shared.refreshSessionIfNeeded()
            // The book or track may have changed while refreshing the session;
            // never start a task for an outdated assignment.
            guard self.activeBookId == bookId,
                  self.activeTrackIndex == expectedTrackIndex,
                  self.activeDownloadTask == nil else { return }
            let token = AppState.shared.token

            let url: URL
            if trackPath.hasPrefix("http") {
                guard let validURL = URL(string: trackPath) else {
                    print("[Download] Error: Invalid presigned URL: \(trackPath)")
                    self.handleActiveDownloadFailed(error: APIError.invalidResponse)
                    return
                }
                url = validURL
            } else {
                let fullPath = baseURL + (trackPath.hasPrefix("/") ? "" : "/") + trackPath
                guard var components = URLComponents(string: fullPath) else {
                    print("[Download] Error: Invalid track URL components for path: \(fullPath)")
                    self.handleActiveDownloadFailed(error: APIError.invalidResponse)
                    return
                }
                var queryItems = components.queryItems ?? []
                if !token.isEmpty && !queryItems.contains(where: { $0.name == "token" }) {
                    queryItems.append(URLQueryItem(name: "token", value: token))
                }
                components.queryItems = queryItems
                guard let validURL = components.url else {
                    self.handleActiveDownloadFailed(error: APIError.invalidResponse)
                    return
                }
                url = validURL
            }

            var request = URLRequest(url: url)
            if !trackPath.hasPrefix("http") && !token.isEmpty {
                request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            }

            let fileURL = downloadsDirectory.appendingPathComponent("\(bookId)_resume.dat")
            if let resumeData = try? Data(contentsOf: fileURL) {
                try? fm.removeItem(at: fileURL)
                let task = urlSession.downloadTask(withResumeData: resumeData)
                self.activeDownloadTask = task
            } else {
                let task = urlSession.downloadTask(with: request)
                self.activeDownloadTask = task
            }

            if let index = downloads.firstIndex(where: { $0.libraryItemId == bookId }) {
                downloads[index].status = .downloading
            }
            activeDownloads[bookId] = downloads.first(where: { $0.libraryItemId == bookId })?.progress ?? 0.0
            guard let task = activeDownloadTask else { return }
            taskContexts[task.taskIdentifier] = DownloadTaskContext(
                bookId: bookId,
                trackIndex: expectedTrackIndex
            )
            task.resume()
        }
    }

    private func handleActiveDownloadFailed(error: Error) {
        guard let bookId = activeBookId else { return }

        if let index = downloads.firstIndex(where: { $0.libraryItemId == bookId }) {
            downloads[index].status = .failed
            downloads[index].progress = 0.0
        }
        activeDownloads.removeValue(forKey: bookId)

        activeBookId = nil
        activeDownloadTask = nil
        saveDownloadsIndex()
        processQueue()
    }

    private func fileExtension(for mimeType: String, urlPath: String) -> String {
        let pathExt = URL(fileURLWithPath: urlPath).pathExtension.lowercased()
        let knownAudioExtensions: Set<String> = [
            "m4b", "mp3", "m4a", "flac", "opus", "ogg", "oga", "ogv",
            "aac", "wav", "webm", "webma", "wma", "aiff", "aif",
            "caf", "awb", "mka", "mkv", "mp4"
        ]
        if !pathExt.isEmpty && knownAudioExtensions.contains(pathExt) {
            return pathExt
        }

        let lowerMime = mimeType.lowercased()
        if lowerMime.contains("audio/x-m4b") || lowerMime.contains("m4b") {
            return "m4b"
        } else if lowerMime.contains("audio/mpeg") || lowerMime.contains("mp3") {
            return "mp3"
        } else if lowerMime.contains("audio/x-m4a") || lowerMime.contains("m4a") {
            return "m4a"
        } else if lowerMime.contains("audio/mp4") {
            return pathExt == "m4b" ? "m4b" : "m4a"
        } else if lowerMime.contains("audio/flac") || lowerMime.contains("flac") {
            return "flac"
        } else if lowerMime.contains("audio/opus") || lowerMime.contains("opus") {
            return "opus"
        } else if lowerMime.contains("audio/ogg") || lowerMime.contains("ogg") {
            return "ogg"
        } else if lowerMime.contains("audio/aac") || lowerMime.contains("aac") {
            return "aac"
        } else if lowerMime.contains("audio/wav") || lowerMime.contains("audio/x-wav") || lowerMime.contains("wav") {
            return "wav"
        } else if lowerMime.contains("audio/webm") || lowerMime.contains("webm") {
            return "webm"
        } else if lowerMime.contains("audio/x-ms-wma") || lowerMime.contains("wma") {
            return "wma"
        } else if lowerMime.contains("audio/aiff") || lowerMime.contains("audio/x-aiff") || lowerMime.contains("aiff") || lowerMime.contains("aif") {
            return "aiff"
        } else if lowerMime.contains("audio/x-caf") || lowerMime.contains("caf") {
            return "caf"
        } else if lowerMime.contains("audio/amr-wb") || lowerMime.contains("awb") {
            return "awb"
        } else if lowerMime.contains("audio/x-matroska") || lowerMime.contains("mka") {
            return "mka"
        }
        return pathExt.isEmpty ? "m4a" : pathExt
    }

    private func loadDownloads() {
        let fileURL = downloadsDirectory.appendingPathComponent("downloads.json")
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode([Download].self, from: data) else {
            return
        }
        self.downloads = decoded.map {
            var dl = $0
            if dl.status == .downloading || dl.status == .pending {
                dl.status = .failed
                dl.progress = 0.0
            }
            return dl
        }
    }

    private func saveDownloadsIndex() {
        let fileURL = downloadsDirectory.appendingPathComponent("downloads.json")
        try? fm.createDirectory(at: downloadsDirectory, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(downloads) {
            try? data.write(to: fileURL)
        }
    }

    /// Stable identity of a track URL: scheme/host/query are dropped because
    /// both the download manifest and every playback session carry freshly
    /// presigned URLs whose signatures differ on every request.
    private static func stableTrackKey(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let url = URL(string: trimmed), let host = url.host, !host.isEmpty {
            return url.path
        }
        // Relative path: strip query/fragment manually.
        return trimmed.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? trimmed
    }

    public func getLocalTrackURL(bookId: String, trackPath: String) -> URL? {
        guard let download = downloads.first(where: { $0.libraryItemId == bookId && $0.status == .completed }) else {
            return nil
        }

        let fileManager = FileManager.default
        let docs = fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let bookDir = docs.appendingPathComponent("Downloads/\(bookId)", isDirectory: true)

        let trackPaths = download.audioTracks
        let key = Self.stableTrackKey(trackPath)
        var matchedIndex: Int?
        if let exact = trackPaths.firstIndex(of: trackPath) {
            matchedIndex = exact
        } else if let byPath = trackPaths.firstIndex(where: { Self.stableTrackKey($0) == key }) {
            matchedIndex = byPath
        }

        guard let files = try? fileManager.contentsOfDirectory(at: bookDir, includingPropertiesForKeys: nil) else {
            return nil
        }

        // Never hand a pre-existing corrupted download to the player. The old
        // download delegate filed a cancelled download's bytes under whichever
        // book started next, so Sapiens' track_0 could literally be a Dark
        // Psychology chapter. Reading that file plays the wrong book while the
        // title says Sapiens. Validate byte sizes against the manifest: a
        // mismatch removes the file, re-queues a clean download, and returns
        // nil so this session streams the correct audio from B2 immediately.
        guard isCompletedDownloadIntact(download, files: files) else {
            repairCorruptedDownload(download, reason: "downloaded files do not match the manifest sizes")
            return nil
        }

        if let index = matchedIndex,
           let match = files.first(where: { $0.lastPathComponent.hasPrefix("track_\(index).") }) {
            return match
        }

        // Only a single-track download can safely fall back to track_0. Doing
        // this for multi-track books made every track resolve to chapter 1
        // because presigned URLs never string-match across sessions.
        if trackPaths.count == 1,
           let match = files.first(where: { $0.lastPathComponent.hasPrefix("track_0.") }) {
            return match
        }

        return nil
    }

    private func localFileSize(_ url: URL) -> Int64 {
        (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int64) ?? 0
    }

    /// Checks that the files on disk are the bytes the manifest promised.
    ///
    /// New downloads carry per-track sizes. Legacy downloads (written before
    /// `trackSizes` existed) only carry the book total; a single-track book can
    /// still be verified exactly against that total, which is the shape of the
    /// Sapiens/Dark-Psychology corruption. Multi-track legacy downloads have no
    /// per-track reference to check against, so they are validated lazily by
    /// `scheduleLegacyTrackSizeRefresh` and trusted meanwhile.
    private func isCompletedDownloadIntact(_ download: Download, files: [URL]) -> Bool {
        var localSizes: [Int: Int64] = [:]
        for file in files {
            let name = file.lastPathComponent
            guard name.hasPrefix("track_") else { continue }
            let rest = name.dropFirst("track_".count)
            let digits = rest.prefix(while: { $0.isNumber })
            guard !digits.isEmpty, let index = Int(digits) else { continue }
            localSizes[index] = localFileSize(file)
        }

        switch DownloadIntegrityPolicy.evaluate(
            trackCount: download.audioTracks.count,
            trackSizes: download.trackSizes,
            totalSize: download.totalSize,
            localFileSizes: localSizes
        ) {
        case .intact:
            return true
        case .corrupt:
            return false
        case .legacyNeedsManifest(let trustWhileRefreshing):
            scheduleLegacyTrackSizeRefresh(download)
            return trustWhileRefreshing
        }
    }

    private func scheduleLegacyTrackSizeRefresh(_ download: Download) {
        let bookId = download.libraryItemId
        Task { @MainActor [weak self] in
            guard let self else { return }
            guard let index = self.downloads.firstIndex(where: { $0.libraryItemId == bookId }),
                  self.downloads[index].status == .completed,
                  self.downloads[index].trackSizes == nil else { return }
            do {
                let manifest = try await AudiobookphileAPI.shared.getDownloadManifest(libraryItemId: bookId)
                guard let currentIndex = self.downloads.firstIndex(where: { $0.libraryItemId == bookId }),
                      self.downloads[currentIndex].status == .completed else { return }
                let sizes = manifest.tracks.map { $0.size }
                guard sizes.count == self.downloads[currentIndex].audioTracks.count else { return }
                self.downloads[currentIndex].trackSizes = sizes
                self.downloads[currentIndex].totalSize = manifest.totalSize
                self.saveDownloadsIndex()

                // Validate the legacy files right now instead of waiting for
                // another play: if the bytes don't match the manifest, remove
                // them and re-queue a clean copy.
                let updated = self.downloads[currentIndex]
                let bookDir = self.downloadsDirectory.appendingPathComponent(bookId, isDirectory: true)
                if let files = try? self.fm.contentsOfDirectory(at: bookDir, includingPropertiesForKeys: nil),
                   !self.isCompletedDownloadIntact(updated, files: files) {
                    self.repairCorruptedDownload(updated, reason: "legacy download does not match manifest sizes")
                }
            } catch {
                print("[Download] Could not refresh manifest for \(bookId): \(error)")
            }
        }
    }

    /// Deletes a download whose local bytes are corrupt and re-queues it. The
    /// caller returns nil from `getLocalTrackURL` so playback streams the B2
    /// object instead of playing the wrong audio.
    private func repairCorruptedDownload(_ download: Download, reason: String) {
        let bookId = download.libraryItemId
        print("[Download] Corrupted download for \(bookId) (\(reason)) — removing and re-downloading")
        let bookDir = downloadsDirectory.appendingPathComponent(bookId, isDirectory: true)
        try? fm.removeItem(at: bookDir)
        try? fm.removeItem(at: downloadsDirectory.appendingPathComponent("\(bookId)_resume.dat"))

        if let index = downloads.firstIndex(where: { $0.libraryItemId == bookId }) {
            downloads[index].status = .failed
            downloads[index].progress = 0.0
        }
        activeDownloads.removeValue(forKey: bookId)
        saveDownloadsIndex()

        let settings = AppState.shared.settings
        let blockedByPolicy = settings.downloadPolicy == .never ||
            (settings.downloadPolicy == .wifiOnly && NetworkMonitor.shared.isMetered)
        guard !blockedByPolicy else { return }
        let title = download.title
        Task { @MainActor [weak self] in
            await self?.downloadBook(libraryItemId: bookId, title: title)
        }
    }

    // MARK: - URLSessionDownloadDelegate conformances

    public nonisolated func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        Task { @MainActor in
            guard let context = self.taskContexts[downloadTask.taskIdentifier],
                  self.activeBookId == context.bookId else { return }
            let bookId = context.bookId
            let completedTracksSize = self.trackSizes[bookId]?.prefix(context.trackIndex).reduce(0, +) ?? 0

            if let index = self.downloads.firstIndex(where: { $0.libraryItemId == bookId }) {
                let totalBookSize = self.downloads[index].totalSize
                let currentTotalWritten = completedTracksSize + totalBytesWritten

                let progress = min(0.99, Double(currentTotalWritten) / Double(max(1, totalBookSize)))
                self.downloads[index].progress = progress
                self.activeDownloads[bookId] = progress
            }
        }
    }

    public nonisolated func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        let fm = FileManager.default
        let safeTempURL = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        do {
            try fm.moveItem(at: location, to: safeTempURL)
        } catch {
            print("[Download] Failed to secure temp file: \(error)")
            return
        }

        Task { @MainActor in
            guard let context = self.taskContexts[downloadTask.taskIdentifier] else {
                try? fm.removeItem(at: safeTempURL)
                return
            }
            self.taskContexts.removeValue(forKey: downloadTask.taskIdentifier)
            let bookId = context.bookId
            let trackIndex = context.trackIndex
            // Ignore late callbacks from a cancelled/superseded download so its
            // bytes can never be filed under another book.
            guard self.activeBookId == bookId, self.activeTrackIndex == trackIndex else {
                try? fm.removeItem(at: safeTempURL)
                return
            }
            let trackPaths = self.trackPathsMap[bookId] ?? []
            guard trackIndex < trackPaths.count else {
                try? fm.removeItem(at: safeTempURL)
                return
            }

            let trackPath = trackPaths[trackIndex]
            let bookDir = self.downloadsDirectory.appendingPathComponent(bookId)

            do {
                try self.fm.createDirectory(at: bookDir, withIntermediateDirectories: true)

                let ext = self.fileExtension(for: downloadTask.response?.mimeType ?? "", urlPath: trackPath)
                let destFile = bookDir.appendingPathComponent("track_\(trackIndex).\(ext)")

                if self.fm.fileExists(atPath: destFile.path) {
                    try? self.fm.removeItem(at: destFile)
                }

                try self.fm.moveItem(at: safeTempURL, to: destFile)
                print("[Download] Saved track \(trackIndex) to \(destFile.path)")

                let fileSize = (try? self.fm.attributesOfItem(atPath: destFile.path)[.size] as? Int64) ?? 0
                // A partial/HTML error response or a misfiled task must never be
                // accepted as a finished track: verify the byte count against
                // the manifest before marking it done.
                var expectedSize: Int64 = 0
                if let sizes = self.downloads.first(where: { $0.libraryItemId == bookId })?.trackSizes,
                   trackIndex < sizes.count {
                    expectedSize = sizes[trackIndex]
                }
                if expectedSize > 0 && fileSize != expectedSize {
                    print("[Download] Size mismatch for \(bookId) track \(trackIndex): got \(fileSize), expected \(expectedSize) — discarding")
                    try? self.fm.removeItem(at: destFile)
                    self.handleActiveDownloadFailed(error: APIError.invalidResponse)
                    return
                }
                if self.trackSizes[bookId] == nil {
                    self.trackSizes[bookId] = Array(repeating: 0, count: trackPaths.count)
                }
                self.trackSizes[bookId]?[trackIndex] = fileSize

                // Release the slot before queueing the next track: downloadNextTrack
                // refuses to start while activeDownloadTask is non-nil (its guard
                // against overlapping assignments), so leaving the finished task
                // installed stalled every multi-track download after track 0.
                self.activeDownloadTask = nil
                self.activeTrackIndex = trackIndex + 1
                if self.activeTrackIndex >= trackPaths.count {
                    if let index = self.downloads.firstIndex(where: { $0.libraryItemId == bookId }) {
                        self.downloads[index].status = .completed
                        self.downloads[index].progress = 1.0
                    }
                    self.activeDownloads.removeValue(forKey: bookId)
                    print("[Download] Finished all tracks for book: \(bookId)")
                    self.activeBookId = nil
                    self.activeDownloadTask = nil
                    self.saveDownloadsIndex()
                    self.processQueue()
                } else {
                    self.downloadNextTrack()
                }
            } catch {
                print("[Download] Error moving downloaded track: \(error)")
                self.handleActiveDownloadFailed(error: error)
            }
        }
    }

    public nonisolated func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didCompleteWithError error: Error?
    ) {
        if let error = error {
            Task { @MainActor in
                let context = self.taskContexts.removeValue(forKey: task.taskIdentifier)
                let nsError = error as NSError
                
                // Save resume data only under the task's own book. Falling
                // back to activeBookId filed a cancelled old task's resume
                // data under whichever book started next.
                if let resumeData = nsError.userInfo[NSURLSessionDownloadTaskResumeData] as? Data,
                   let bookId = context?.bookId {
                    let fileURL = self.downloadsDirectory.appendingPathComponent("\(bookId)_resume.dat")
                    try? resumeData.write(to: fileURL)
                }
                
                if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled {
                    return
                }
                if let context, self.activeBookId != context.bookId { return }
                self.handleActiveDownloadFailed(error: error)
            }
        }
    }
}

public struct DownloadsView: View {
    var downloadService = DownloadService.shared
    @State var selectedBook: Book?
    @State var showClearConfirmation = false

    public init() {}

    public var body: some View {
        ZStack {
            FluidAuraBackground()

            if downloadService.downloads.isEmpty {
                emptyState
            } else {
                downloadsList
            }
        }
        .audiobookphileNavigationToolbar(title: "Downloads")
        .sheet(item: $selectedBook) { book in
            BookDetailView(book: book)
        }
        .confirmationDialog(
            "Clear Completed Downloads?",
            isPresented: $showClearConfirmation,
            titleVisibility: .visible
        ) {
            Button("Delete All Completed Downloads", role: .destructive) {
                downloadService.deleteAllCompletedDownloads()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This will remove all downloaded audio files from this device to free up storage space. Your listening progress will remain saved.")
        }
    }

    // MARK: - Views

    private var emptyState: some View {
        VStack(spacing: 20) {
            Image(systemName: "arrow.down.circle")
                .font(.system(size: 60))
                .foregroundStyle(.secondary)

            Text("No downloads yet")
                .font(.title3)
                .foregroundStyle(.primary)

            Text("Downloaded audiobooks and episodes will appear here for offline listening.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
        }
    }

    private var pendingDownloads: [Download] {
        downloadService.downloads.filter { $0.status != .completed }
    }

    private var completedDownloads: [Download] {
        downloadService.downloads.filter { $0.status == .completed }
    }

    @ViewBuilder
    private func pendingDownloadRow(_ download: Download) -> some View {
        let isDownloading = download.status == .downloading
        let isPaused = download.status == .paused
        if isDownloading || isPaused {
            ActiveDownloadRow(download: download)
        } else {
            QueueRow(download: download)
        }
    }

    private var downloadsList: some View {
        List {
            // Offline Storage Overview
            Section {
                HStack(spacing: 14) {
                    Circle()
                        .fill(Color.appPrimary.opacity(0.15))
                        .frame(width: 44, height: 44)
                        .overlay {
                            Image(systemName: "internaldrive.fill")
                                .font(.title3)
                                .foregroundStyle(Color.appPrimary)
                        }

                    VStack(alignment: .leading, spacing: 3) {
                        Text("Offline Storage")
                            .font(.headline)
                            .foregroundStyle(.primary)
                        Text("\(ByteCountFormatter.string(fromByteCount: downloadService.totalDownloadedBytes, countStyle: .file)) • \(completedDownloads.count) \(completedDownloads.count == 1 ? "Audiobook" : "Audiobooks")")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    if !completedDownloads.isEmpty {
                        Button(role: .destructive) {
                            showClearConfirmation = true
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "trash")
                                Text("Clear")
                            }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.red)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color.red.opacity(0.12))
                            .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 4)
            }
            .listRowBackground(DesignTokens.Color.surface.opacity(0.5))

            // Active Downloads
            if !pendingDownloads.isEmpty {
                Section {
                    ForEach(pendingDownloads) { download in
                        pendingDownloadRow(download)
                    }
                } header: {
                    Text("Downloading")
                        .foregroundStyle(Color.appPrimary)
                }
                .listRowBackground(DesignTokens.Color.surface.opacity(0.5))
            }

            // Completed Downloads
            Section {
                ForEach(completedDownloads) { download in
                    DownloadedBookRow(download: download)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            #if os(iOS) && !SKIP
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            #endif
                            let book = Book(
                                id: download.libraryItemId,
                                title: download.title,
                                author: download.author,
                                duration: download.duration
                            )
                            selectedBook = book
                        }
                }
                .onDelete { indexSet in
                    deleteDownloads(at: indexSet)
                }
            } header: {
                Text("Downloaded")
                    .foregroundStyle(.secondary)
            }
            .listRowBackground(DesignTokens.Color.surface.opacity(0.5))

            // Bottom clearance for floating MiniPlayer
            Section {
                Color.clear
                    .frame(height: 80)
                    .listRowBackground(Color.clear)
            }
        }
        .scrollContentBackground(.hidden)
    }

    // MARK: - Actions

    private func deleteDownloads(at offsets: IndexSet) {
        let completed = downloadService.downloads.filter { $0.status == .completed }
        offsets.forEach { index in
            let download = completed[index]
            try? downloadService.deleteDownload(bookId: download.libraryItemId)
        }
    }
}

// MARK: - Active Download Row

public struct ActiveDownloadRow: View {
    public let download: Download

    public init(download: Download) {
        self.download = download
    }

    public var body: some View {
        HStack(spacing: 12) {
            // Cover
            SmartAsyncImage(url: AppState.shared.getCoverURL(itemId: download.libraryItemId)) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.gray.opacity(0.3))
                    .overlay {
                        Image(systemName: "book.closed")
                            .foregroundStyle(.white.opacity(0.3))
                    }
            }
            .frame(width: 40, height: 60)
            .clipShape(RoundedRectangle(cornerRadius: 4))

            VStack(alignment: .leading, spacing: 6) {
                Text(download.title)
                    .font(.headline)
                    .foregroundStyle(.white)
                    .lineLimit(1)

                ProgressView(value: download.progress)
                    .tint(download.status == .paused ? .gray : .appPrimary)

                HStack {
                    Text(download.status == .paused ? "Paused" : "\(Int(download.progress * 100))%")
                        .font(.caption)
                        .foregroundStyle(download.status == .paused ? .gray : Color.appPrimary)

                    Spacer()

                    Text(ByteCountFormatter.string(fromByteCount: download.totalSize, countStyle: .file))
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.5))
                }
            }

            if download.status == .paused {
                Button {
                    DownloadService.shared.resumeDownload(bookId: download.libraryItemId)
                } label: {
                    Image(systemName: "play.circle.fill")
                        .foregroundStyle(.white.opacity(0.8))
                        .font(.title2)
                }
            } else {
                Button {
                    DownloadService.shared.pauseDownload(bookId: download.libraryItemId)
                } label: {
                    Image(systemName: "pause.circle.fill")
                        .foregroundStyle(.white.opacity(0.8))
                        .font(.title2)
                        .applyConnectPulseEffect(isAnimating: download.status == .downloading)
                }
            }

            Button {
                DownloadService.shared.cancelDownload(bookId: download.libraryItemId)
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.white.opacity(0.4))
            }
        }
        .padding(.vertical, 8)
    }
}

// MARK: - Queue Row

public struct QueueRow: View {
    public let download: Download

    public init(download: Download) {
        self.download = download
    }

    public var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "hourglass")
                .foregroundStyle(.white.opacity(0.5))
                .frame(width: 40)

            VStack(alignment: .leading, spacing: 4) {
                Text(download.title)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.8))

                Text("Waiting...")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.5))
            }

            Spacer()

            Button {
                DownloadService.shared.resumeDownload(bookId: download.libraryItemId)
            } label: {
                Image(systemName: "arrow.up.circle.fill")
                    .foregroundStyle(Color.appPrimary)
                    .font(.title3)
            }

            Button {
                DownloadService.shared.cancelDownload(bookId: download.libraryItemId)
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.white.opacity(0.4))
            }
        }
    }
}

// MARK: - Downloaded Book Row

public struct DownloadedBookRow: View {
    public let download: Download

    public init(download: Download) {
        self.download = download
    }

    public var body: some View {
        HStack(spacing: 16) {
            // Cover
            SmartAsyncImage(url: AppState.shared.getCoverURL(itemId: download.libraryItemId)) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color.appPrimary.opacity(0.15))
                    .overlay {
                        Image(systemName: "book.fill")
                            .foregroundStyle(.white.opacity(0.3))
                    }
            }
            .frame(width: 45, height: 68)
            .clipShape(RoundedRectangle(cornerRadius: 6))

            VStack(alignment: .leading, spacing: 4) {
                Text(download.title)
                    .font(.headline)
                    .foregroundStyle(.white)

                Text(download.author)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.7))

                HStack(spacing: 6) {
                    if let duration = download.duration {
                        Image(systemName: "clock")
                            .font(.caption2)
                        let hours = Int(duration) / 3600
                        let minutes = (Int(duration) % 3600) / 60
                        Text("\(hours)h \(minutes)m")
                            .font(.caption)

                        Text("•")
                    }

                    Text(ByteCountFormatter.string(fromByteCount: download.totalSize, countStyle: .file))
                        .font(.caption)
                }
                .foregroundStyle(.white.opacity(0.5))
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.3))
        }
        .padding(.vertical, 4)
    }
}
