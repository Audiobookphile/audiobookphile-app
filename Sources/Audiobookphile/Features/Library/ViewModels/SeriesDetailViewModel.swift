//
//  SeriesDetailViewModel.swift
//  Audiobookphile
//
//  ViewModel for Series Detail views with Liquid Glass design system.
//  Compatible with Swift 6.3 and Skip.
//

import SwiftUI
import Observation

@Observable
@MainActor
public class SeriesDetailViewModel {
    public let seriesName: String
    public let libraryId: String?
    public var seriesSummary: SeriesSummary?
    public var books: [Book] = []
    public var isLoading = true
    public var errorMessage: String?

    public var service: LibraryServiceProtocol

    public init(seriesName: String, libraryId: String?, service: LibraryServiceProtocol? = nil) {
        self.seriesName = seriesName
        self.libraryId = libraryId
        // Live service only: demo data is injected explicitly by previews/tests.
        self.service = service ?? LiveLibraryService()
        if service == nil {
            preloadCache()
        }
    }

    private struct CacheData: Codable, Sendable {
        let books: [Book]
        let summary: SeriesSummary?
    }

    private var cacheKey: String {
        "series_\(coverCacheHash("\(libraryId ?? "default")|\(seriesName)"))"
    }

    private func preloadCache() {
        guard let cached = LocalCacheService.shared.loadSync(forKey: cacheKey, as: CacheData.self),
              !cached.books.isEmpty else { return }
        books = cached.books
        seriesSummary = cached.summary
        isLoading = false
    }

    public var totalDuration: TimeInterval {
        books.reduce(0) { $0 + $1.duration }
    }

    public var totalDurationFormatted: String {
        let hours = Int(totalDuration) / 3600
        let minutes = (Int(totalDuration) % 3600) / 60
        if hours > 0 {
            return "\(hours)h \(minutes)m"
        } else {
            return "\(minutes)m"
        }
    }

    public var bookCountText: String {
        let count = books.count
        return count == 1 ? "1 Book" : "\(count) Books"
    }

    public var primaryAuthor: String? {
        books.compactMap { $0.author }.first
    }

    public func loadSeries() async {
        if books.isEmpty {
            isLoading = true
        }
        errorMessage = nil

        do {
            let booksResult = try await service.fetchBooksBySeries(seriesName: seriesName, libraryId: libraryId)
            let seriesResult = try await service.fetchSeries(libraryId: libraryId, page: 0, sort: "name")
            guard !Task.isCancelled else { return }

            let summary = seriesResult.results.first {
                $0.name.localizedCaseInsensitiveCompare(seriesName) == .orderedSame ||
                $0.name.localizedCaseInsensitiveContains(seriesName)
            }
            self.books = booksResult
            self.seriesSummary = summary
            self.isLoading = false
            if !booksResult.isEmpty {
                await LocalCacheService.shared.save(CacheData(books: booksResult, summary: summary), forKey: cacheKey)
            }
        } catch {
            if Task.isCancelled || error is CancellationError { return }
            if books.isEmpty {
                self.errorMessage = error.localizedDescription
            }
            self.isLoading = false
        }
    }
}
