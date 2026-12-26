//
//  BookshelfViewModel.swift
//  Audiobookphile
//

import SwiftUI
import Observation

public enum BookshelfFilter: String, CaseIterable, Identifiable, Sendable {
    case all = "All"
    case inProgress = "In Progress"
    case notStarted = "Not Started"
    case finished = "Finished"
    case downloaded = "Downloaded"
    case series = "Series"

    public var id: String { rawValue }

    public var iconName: String {
        switch self {
        case .all: return "books.vertical.fill"
        case .inProgress: return "waveform"
        case .notStarted: return "circle"
        case .finished: return "checkmark.circle.fill"
        case .downloaded: return "arrow.down.circle.fill"
        case .series: return "square.stack.3d.up.fill"
        }
    }
}

public enum BookshelfSortOption: String, CaseIterable, Identifiable, Sendable {
    case recentlyAdded = "Recently Added"
    case oldestAdded = "Oldest Added"
    case titleAZ = "Title (A-Z)"
    case titleZA = "Title (Z-A)"
    case authorAZ = "Author (A-Z)"
    case authorZA = "Author (Z-A)"
    case longestDuration = "Longest"
    case shortestDuration = "Shortest"

    public var id: String { rawValue }

    public var sortKey: String {
        switch self {
        case .recentlyAdded, .oldestAdded: return "addedAt"
        case .titleAZ, .titleZA: return "title"
        case .authorAZ, .authorZA: return "author"
        case .longestDuration, .shortestDuration: return "duration"
        }
    }

    public var isDesc: Bool {
        switch self {
        case .recentlyAdded, .titleZA, .authorZA, .longestDuration: return true
        case .oldestAdded, .titleAZ, .authorAZ, .shortestDuration: return false
        }
    }

    public static func from(sort: String, desc: Bool) -> BookshelfSortOption {
        switch sort {
        case "title":
            return desc ? .titleZA : .titleAZ
        case "author":
            return desc ? .authorZA : .authorAZ
        case "duration":
            return desc ? .longestDuration : .shortestDuration
        default:
            return desc ? .recentlyAdded : .oldestAdded
        }
    }
}

@Observable
@MainActor
public class BookshelfViewModel {
    public var books: [Book] = []
    public var filteredBooks: [Book] = []
    public var continueListening: [Book] = []
    public var continueSeries: [Book] = []
    public var currentLibrary: Library?
    public var selectedBook: Book?
    public var listeningStreak: Int = 0
    public var isLoading = true
    public var errorMessage: String?

    // Filter & Search State
    public var selectedFilter: BookshelfFilter = .all {
        didSet { applyFilter() }
    }
    public var selectedSort: BookshelfSortOption = .recentlyAdded
    public var filterSearchText: String = "" {
        didSet { applyFilter() }
    }

    // Pagination State
    public var currentPage: Int = 0
    public var pageSize: Int = 48 // Slim list payloads arrive in pages; 0 = unlimited (slow for large libraries)
    public var totalBooksCount: Int = 0
    public var hasMorePages: Bool = false
    public var isLoadingNextPage: Bool = false
    public var currentSort: String = "addedAt"
    public var currentDesc: Bool = true

    public var totalBooks: Int { totalBooksCount > 0 ? totalBooksCount : books.count }
    public var inProgressCount: Int { continueListening.count }
    public var coverAspectRatio: CGFloat {
        // Enforce exact 1:1 square ratio for all audiobooks across all libraries
        return 1.0
    }

    public var totalDurationFormatted: String {
        let totalSeconds = books.reduce(0) { $0 + $1.duration }
        let hours = Int(totalSeconds) / 3600
        return "\(hours)"
    }

    private var customService: LibraryServiceProtocol?
    private var loadedLibraryId: String?
    private var loadGeneration = 0

    public init(service: LibraryServiceProtocol? = nil) {
        self.customService = service
        // Warm the view model from the on-disk snapshot synchronously so the
        // very first rendered frame already shows the user's own books.
        if service == nil {
            preloadCachedLibrary()
        }
    }

    public struct BookshelfCacheData: Codable, Sendable {
        public let books: [Book]
        public let total: Int
        public let page: Int
        /// When this snapshot was fetched; drives the SWR freshness window so
        /// quick tab switches don't re-hit the network.
        public let fetchedAt: Date?

        public init(books: [Book], total: Int, page: Int, fetchedAt: Date? = nil) {
            self.books = books
            self.total = total
            self.page = page
            self.fetchedAt = fetchedAt
        }
    }

    /// A snapshot younger than this is served from cache without a network
    /// refresh. Explicit refresh (pull-to-refresh) bypasses it.
    private static let cacheFreshnessWindow: TimeInterval = 15

    private func cacheKey(libraryId: String?, sort: String, desc: Bool) -> String {
        "bookshelf_\(libraryId ?? "default")_\(sort)_\(desc)"
    }

    private func preloadCachedLibrary() {
        let libraryId = AppState.shared.currentLibraryId
        let key = cacheKey(libraryId: libraryId, sort: currentSort, desc: currentDesc)
        if let cached = LocalCacheService.shared.loadSync(forKey: key, as: BookshelfCacheData.self), !cached.books.isEmpty {
            books = cached.books
            totalBooksCount = cached.total
            currentPage = cached.page
            hasMorePages = pageSize > 0 && books.count < cached.total
            loadedLibraryId = libraryId
            applyFilter()
            isLoading = false
        }
        if let cachedContinue = LocalCacheService.shared.loadSync(forKey: "continue_\(libraryId ?? "default")", as: [Book].self), !cachedContinue.isEmpty {
            continueListening = cachedContinue
        }
        if let cachedSeries = LocalCacheService.shared.loadSync(forKey: "continueSeries_\(libraryId ?? "default")", as: [Book].self), !cachedSeries.isEmpty {
            continueSeries = cachedSeries
        }
        if AppState.shared.isAuthenticated,
           let cachedStreak = LocalCacheService.shared.loadSync(forKey: "streak_\(libraryId ?? "default")", as: Int.self),
           cachedStreak > 0 {
            listeningStreak = cachedStreak
        }
    }

    private func isCancellation(_ error: Error) -> Bool {
        if error is CancellationError { return true }
        let nsError = error as NSError
        return nsError.domain == "NSURLErrorDomain" && nsError.code == -999
    }

    public func loadLibrary(libraryId: String?, isAuthenticated: Bool, sort: String = "addedAt", desc: Bool = true, forceRefresh: Bool = false) async {
        let cacheKey = cacheKey(libraryId: libraryId, sort: sort, desc: desc)
        let continueKey = "continue_\(libraryId ?? "default")"
        let continueSeriesKey = "continueSeries_\(libraryId ?? "default")"
        let streakKey = "streak_\(libraryId ?? "default")"

        loadGeneration += 1
        let generation = loadGeneration

        self.currentPage = 0
        self.currentSort = sort
        self.currentDesc = desc
        self.selectedSort = BookshelfSortOption.from(sort: sort, desc: desc)
        self.errorMessage = nil

        // Never fabricate demo data in the live app. MockLibraryService is
        // only used when a service is explicitly injected (previews/tests);
        // an unauthenticated cold start shows the empty/connect state.
        guard isAuthenticated || customService != nil else {
            books = []
            filteredBooks = []
            continueListening = []
            continueSeries = []
            listeningStreak = 0
            totalBooksCount = 0
            hasMorePages = false
            loadedLibraryId = libraryId
            isLoading = false
            return
        }

        // Switching libraries must not leave the previous library's books on
        // screen while the new one loads.
        if loadedLibraryId != libraryId {
            loadedLibraryId = libraryId
            books = []
            filteredBooks = []
            continueListening = []
            continueSeries = []
            totalBooksCount = 0
            currentPage = 0
            hasMorePages = false
            listeningStreak = 0
            isLoading = true
        }

        // Synchronous disk snapshot: paints real books on the first frame and
        // serves as the stale-while-revalidate copy while the refresh runs.
        var servedFreshCache = false
        if let cached = LocalCacheService.shared.loadSync(forKey: cacheKey, as: BookshelfCacheData.self), !cached.books.isEmpty {
            self.books = cached.books
            self.totalBooksCount = cached.total
            self.currentPage = cached.page
            self.hasMorePages = pageSize > 0 && self.books.count < cached.total
            applyFilter()
            isLoading = false
            if customService == nil, !forceRefresh, let fetchedAt = cached.fetchedAt,
               Date().timeIntervalSince(fetchedAt) < Self.cacheFreshnessWindow {
                servedFreshCache = true
            }
        } else if books.isEmpty {
            isLoading = true
        }

        if let cachedContinue = LocalCacheService.shared.loadSync(forKey: continueKey, as: [Book].self), !cachedContinue.isEmpty {
            self.continueListening = cachedContinue
        }
        if let cachedSeries = LocalCacheService.shared.loadSync(forKey: continueSeriesKey, as: [Book].self), !cachedSeries.isEmpty {
            self.continueSeries = cachedSeries
        }
        if isAuthenticated, let cachedStreak = LocalCacheService.shared.loadSync(forKey: streakKey, as: Int.self), cachedStreak > 0 {
            self.listeningStreak = cachedStreak
        }

        // Sync current library from AppState
        if let id = libraryId {
            self.currentLibrary = AppState.shared.libraries.first { $0.id == id }
        }

        // Fresh cache: render instantly and skip the redundant network pass
        // (e.g. switching Home ↔ Library within the freshness window).
        if servedFreshCache {
            return
        }

        let service: LibraryServiceProtocol = customService ?? LiveLibraryService()
        if customService == nil, isAuthenticated {
            let authToken = AppState.shared.token
            let base = AppState.shared.serverURL
            await AudiobookphileAPI.shared.ensureConfigured(serverURL: base, token: authToken)
        }

        // Kick off the secondary fetches immediately so they overlap with the
        // books page request instead of adding round trips after it. The
        // personalized shelves call is coalesced by PersonalizedShelfCache, so
        // continue-listening and continue-series share one network request.
        let continueTask = Task { @MainActor in
            try await service.fetchContinueListening(libraryId: libraryId)
        }
        let seriesTask = Task { @MainActor in
            try await service.fetchContinueSeries(libraryId: libraryId)
        }
        let statsTask: Task<UserStatsData?, Never> = Task { @MainActor in
            guard isAuthenticated else { return nil }
            return try? await AudiobookphileAPI.shared.getUserStats()
        }
        defer {
            continueTask.cancel()
            seriesTask.cancel()
            statsTask.cancel()
        }

        do {
            let response = try await service.fetchPaginatedLibraryItems(
                libraryId: libraryId,
                page: 0,
                limit: pageSize,
                sort: sort,
                desc: desc
            )
            guard generation == loadGeneration, !Task.isCancelled else { return }

            self.books = response.results
            self.totalBooksCount = response.total
            self.currentPage = 0
            self.hasMorePages = pageSize > 0 && self.books.count < response.total
            self.errorMessage = nil
            applyFilter()

            let cacheData = BookshelfCacheData(books: response.results, total: response.total, page: 0, fetchedAt: Date())
            await LocalCacheService.shared.save(cacheData, forKey: cacheKey)
        } catch {
            if Task.isCancelled || isCancellation(error) || generation != loadGeneration { return }
            print("[BookshelfViewModel] Failed to load library items: \(error)")
            // Stale-while-revalidate: keep real cached books on screen when a
            // refresh fails (offline / server hiccup); only surface an error
            // when there is nothing to show.
            if self.books.isEmpty {
                self.errorMessage = error.localizedDescription
            }
        }

        guard generation == loadGeneration, !Task.isCancelled else { return }

        // Fetch continue listening independently so failures do not discard library items
        do {
            let fetched = try await continueTask.value
            guard generation == loadGeneration, !Task.isCancelled else { return }
            self.continueListening = fetched
            await LocalCacheService.shared.save(fetched, forKey: continueKey)
        } catch {
            if !Task.isCancelled && !isCancellation(error) {
                print("[BookshelfViewModel] Failed to fetch continue listening: \(error)")
            }
        }

        guard generation == loadGeneration, !Task.isCancelled else { return }

        // Fetch continue series independently so failures do not discard library items
        do {
            let fetched = try await seriesTask.value
            guard generation == loadGeneration, !Task.isCancelled else { return }
            self.continueSeries = fetched
            await LocalCacheService.shared.save(fetched, forKey: continueSeriesKey)
        } catch {
            if !Task.isCancelled && !isCancellation(error) {
                print("[BookshelfViewModel] Failed to fetch continue series: \(error)")
            }
        }

        guard generation == loadGeneration, !Task.isCancelled else { return }

        // Listening streak (never invent one)
        if let userStats = await statsTask.value {
            guard generation == loadGeneration, !Task.isCancelled else { return }
            let streak = ListeningStreakCalculator.calculateStreak(sessions: userStats.recentSessions)
            self.listeningStreak = streak
            await LocalCacheService.shared.save(streak, forKey: streakKey)
        }

        guard generation == loadGeneration, !Task.isCancelled else { return }
        isLoading = false
    }

    public func loadNextPageIfNeeded(currentBook book: Book, libraryId: String?, isAuthenticated: Bool) async {
        guard isAuthenticated || customService != nil else { return }
        guard hasMorePages, !isLoadingNextPage, !isLoading else { return }

        // Trigger loading when reaching within 6 books of the end of the loaded list
        guard let index = filteredBooks.firstIndex(where: { $0.id == book.id }),
              index >= filteredBooks.count - 6 else {
            return
        }

        isLoadingNextPage = true
        let nextPage = currentPage + 1

        let service: LibraryServiceProtocol = customService ?? LiveLibraryService()

        do {
            let response = try await service.fetchPaginatedLibraryItems(
                libraryId: libraryId,
                page: nextPage,
                limit: pageSize,
                sort: currentSort,
                desc: currentDesc
            )

            // Deduplicate items against already loaded items
            let existingIds = Set(self.books.map { $0.id })
            let newItems = response.results.filter { !existingIds.contains($0.id) }

            if !newItems.isEmpty {
                self.books.append(contentsOf: newItems)
                self.currentPage = nextPage
                self.totalBooksCount = response.total
                applyFilter()
                // Keep the on-disk snapshot in step with the pages the user
                // has already scrolled through, so the next cold start can
                // restore the whole loaded shelf.
                let key = cacheKey(libraryId: libraryId, sort: currentSort, desc: currentDesc)
                let snapshot = BookshelfCacheData(
                    books: self.books,
                    total: response.total,
                    page: nextPage,
                    fetchedAt: Date()
                )
                await LocalCacheService.shared.save(snapshot, forKey: key)
            }

            self.hasMorePages = pageSize > 0 && self.books.count < response.total
        } catch {
            print("[BookshelfViewModel] Failed to fetch page \(nextPage): \(error)")
        }

        isLoadingNextPage = false
    }

    public func setFilter(_ filter: BookshelfFilter) {
        self.selectedFilter = filter
        applyFilter()
    }

    public func setSearchText(_ text: String) {
        self.filterSearchText = text
        applyFilter()
    }

    public func resetFilters() {
        self.selectedFilter = .all
        self.filterSearchText = ""
        applyFilter()
    }

    public func toggleFinished(for book: Book) async {
        let currentlyFinished = book.userMediaProgress?.isFinished ?? false
        let newFinished = !currentlyFinished
        do {
            try await AudiobookphileAPI.shared.updateMediaProgress(libraryItemId: book.id, isFinished: newFinished)
            if let index = books.firstIndex(where: { $0.id == book.id }) {
                var updatedBook = books[index]
                let duration = updatedBook.duration
                let newProgress = MediaProgress(
                    id: updatedBook.userMediaProgress?.id ?? UUID().uuidString,
                    libraryItemId: book.id,
                    episodeId: nil,
                    duration: duration,
                    progress: newFinished ? 1.0 : 0.0,
                    currentTime: newFinished ? duration : 0.0,
                    isFinished: newFinished,
                    hideFromContinueListening: newFinished,
                    lastUpdate: Date(),
                    startedAt: updatedBook.userMediaProgress?.startedAt ?? Date(),
                    finishedAt: newFinished ? Date() : nil
                )
                updatedBook.userMediaProgress = newProgress
                books[index] = updatedBook
                applyFilter()
            }
        } catch {
            print("[BookshelfViewModel] Error updating progress: \(error)")
        }
    }

    public func count(for filter: BookshelfFilter) -> Int {
        switch filter {
        case .all:
            return books.count
        case .inProgress:
            return books.filter {
                guard let progress = $0.userMediaProgress else { return false }
                return !progress.isFinished && progress.progress > 0
            }.count
        case .notStarted:
            return books.filter {
                guard let progress = $0.userMediaProgress else { return true }
                return !progress.isFinished && progress.progress == 0
            }.count
        case .finished:
            return books.filter { $0.userMediaProgress?.isFinished == true }.count
        case .downloaded:
            let downloadedIds = Set(DownloadService.shared.downloads.filter { $0.status == .completed }.map { $0.libraryItemId })
            return books.filter { downloadedIds.contains($0.id) }.count
        case .series:
            return books.filter {
                if let series = $0.seriesName, !series.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    return true
                }
                return false
            }.count
        }
    }

    public func applyFilter() {
        var result = books

        // 1. Filter by category
        switch selectedFilter {
        case .all:
            break
        case .inProgress:
            result = result.filter {
                guard let progress = $0.userMediaProgress else { return false }
                return !progress.isFinished && progress.progress > 0
            }
        case .notStarted:
            result = result.filter {
                guard let progress = $0.userMediaProgress else { return true }
                return !progress.isFinished && progress.progress == 0
            }
        case .finished:
            result = result.filter { $0.userMediaProgress?.isFinished == true }
        case .downloaded:
            // Only touch DownloadService (disk index) when this filter is active
            // — it used to be loaded on every cold-start preload.
            let downloadedIds = Set(DownloadService.shared.downloads.filter { $0.status == .completed }.map { $0.libraryItemId })
            result = result.filter { downloadedIds.contains($0.id) }
        case .series:
            result = result.filter {
                if let series = $0.seriesName, !series.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    return true
                }
                return false
            }
        }

        // 2. Filter by search query if present
        let trimmedQuery = filterSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedQuery.isEmpty {
            result = result.filter { book in
                book.title.localizedCaseInsensitiveContains(trimmedQuery) ||
                (book.author?.localizedCaseInsensitiveContains(trimmedQuery) ?? false) ||
                (book.narrator?.localizedCaseInsensitiveContains(trimmedQuery) ?? false) ||
                (book.seriesName?.localizedCaseInsensitiveContains(trimmedQuery) ?? false)
            }
        }

        self.filteredBooks = result
    }

    public func refresh(libraryId: String?, isAuthenticated: Bool) async {
        await loadLibrary(libraryId: libraryId, isAuthenticated: isAuthenticated, sort: currentSort, desc: currentDesc, forceRefresh: true)
    }

    public func selectBook(_ book: Book) {
        selectedBook = book
    }

    public func playBook(_ book: Book) {
        print("Playing: \(book.title)")
    }

    public func searchResults(for query: String) -> [Book] {
        guard !query.isEmpty else { return [] }
        return books.filter {
            $0.title.localizedCaseInsensitiveContains(query) ||
            ($0.author?.localizedCaseInsensitiveContains(query) ?? false)
        }
    }

    public func changeSort(option: BookshelfSortOption, libraryId: String?, isAuthenticated: Bool) async {
        self.selectedSort = option
        await changeSort(sort: option.sortKey, desc: option.isDesc, libraryId: libraryId, isAuthenticated: isAuthenticated)
    }

    public func changeSort(sort: String, desc: Bool, libraryId: String?, isAuthenticated: Bool) async {
        self.selectedSort = BookshelfSortOption.from(sort: sort, desc: desc)
        guard sort != currentSort || desc != currentDesc else { return }
        await loadLibrary(libraryId: libraryId, isAuthenticated: isAuthenticated, sort: sort, desc: desc)
    }

    public func showFilterOptions() {}
    public func showSettings() {}
    public func showDownloads() {}
    public func showStats() {}
}

public struct LibraryLoadTrigger: Equatable {
    public let libraryId: String?
    public let isAuthenticated: Bool
    /// False while the session restore is still in flight, so views never fire
    /// a load with the placeholder `isAuthenticated = false` state.
    public let authResolved: Bool

    public init(libraryId: String?, isAuthenticated: Bool, authResolved: Bool = true) {
        self.libraryId = libraryId
        self.isAuthenticated = isAuthenticated
        self.authResolved = authResolved
    }
}
