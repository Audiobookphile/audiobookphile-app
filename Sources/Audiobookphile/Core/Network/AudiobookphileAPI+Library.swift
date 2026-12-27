//
//  AudiobookphileAPI+Library.swift
//  Audiobookphile
//
//  Library/bookmark/library-item endpoints of AudiobookphileAPI, moved
//  verbatim into an extension to keep AudiobookphileAPI.swift under the
//  SwiftLint file_length limit. Signatures unchanged (Skip transpilation).
//

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// MARK: - AudiobookphileAPI extension
extension AudiobookphileAPI {
    // MARK: - Libraries

    /// Get all libraries
    public func getLibraries() async throws -> [Library] {
        guard let url = URL(string: APIEndpoint.getLibraries.urlString(baseURL: self.baseURL)) else {
            throw APIError.invalidResponse
        }
        let request = URLRequest(url: url)

        let response: LibrariesResponse = try await executeRequest(request, responseType: LibrariesResponse.self)
        return response.libraries
    }

    /// Get library items (books)
    public func getLibraryItems(libraryId: String, limit: Int? = nil, page: Int = 0, sort: String = "addedAt", desc: Bool = true) async throws -> LibraryItemsResponse {
        guard var components = URLComponents(string: APIEndpoint.getLibraryItems(libraryId: libraryId).urlString(baseURL: self.baseURL)) else {
            throw APIError.invalidResponse
        }
        var queryItems = [
            URLQueryItem(name: "page", value: "\(page)"),
            URLQueryItem(name: "sort", value: sort),
            URLQueryItem(name: "desc", value: desc ? "1" : "0"),
            URLQueryItem(name: "include", value: "progress"),
            // Fold discs / volumes / parts / series into one card so the shelf
            // shows one entry per logical book.
            URLQueryItem(name: "collapseseries", value: "1")
        ]
        if let limit = limit {
            queryItems.append(URLQueryItem(name: "limit", value: "\(limit)"))
        }
        components.queryItems = queryItems

        guard let url = components.url else {
            throw APIError.invalidResponse
        }
        let request = URLRequest(url: url)
        return try await executeRequest(request, responseType: LibraryItemsResponse.self)
    }

    /// Trigger Z.AI smart sorting for library items by criteria
    public func smartSortLibraryItems(libraryId: String, criteria: String = "chronological reading order") async throws -> [String] {
        guard let url = URL(string: APIEndpoint.getLibrarySmartSort(libraryId: libraryId).urlString(baseURL: self.baseURL)) else {
            throw APIError.invalidResponse
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["criteria": criteria])

        struct SmartSortResponse: Decodable {
            let sortedIds: [String]
            let provider: String?
        }
        let res: SmartSortResponse = try await executeRequest(request, responseType: SmartSortResponse.self)
        return res.sortedIds
    }

    /// Trigger backend deduplication for library items
    public func deduplicateLibraryItems(libraryId: String) async throws -> Int {
        guard let url = URL(string: APIEndpoint.getLibraryDeduplicate(libraryId: libraryId).urlString(baseURL: self.baseURL)) else {
            throw APIError.invalidResponse
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"

        struct DeduplicateResponse: Decodable {
            let success: Bool
            let removedCount: Int?
        }
        let res: DeduplicateResponse = try await executeRequest(request, responseType: DeduplicateResponse.self)
        return res.removedCount ?? 0
    }

    /// Search library
    public func searchLibrary(libraryId: String, query: String, limit: Int = 12) async throws -> SearchResponse {
        guard var components = URLComponents(string: APIEndpoint.searchLibrary(libraryId: libraryId).urlString(baseURL: self.baseURL)) else {
            throw APIError.invalidResponse
        }
        components.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "limit", value: "\(limit)")
        ]

        guard let url = components.url else {
            throw APIError.invalidResponse
        }
        let request = URLRequest(url: url)
        return try await executeRequest(request, responseType: SearchResponse.self)
    }

    /// Fetch personalized shelves (continue listening, recently added, etc.)
    public func getLibraryPersonalized(libraryId: String) async throws -> [PersonalizedShelf] {
        guard let url = URL(string: APIEndpoint.getPersonalized(libraryId: libraryId).urlString(baseURL: self.baseURL)) else {
            throw APIError.invalidResponse
        }
        let request = URLRequest(url: url)
        return try await executeRequest(request, responseType: [PersonalizedShelf].self)
    }

    /// Batch fetch multiple library items by IDs in a single HTTP request
    public func getBatchLibraryItems(itemIds: [String]) async throws -> [Book] {
        guard let url = URL(string: APIEndpoint.getBatchItems.urlString(baseURL: self.baseURL)) else {
            throw APIError.invalidResponse
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body = ["itemIds": Array(itemIds.prefix(50))]
        request.httpBody = try JSONEncoder().encode(body)

        struct BatchResponse: Decodable {
            let items: [Book]
        }
        let response: BatchResponse = try await executeRequest(request, responseType: BatchResponse.self)
        return response.items
    }

    private struct SemanticEdgeResponse: Codable, Sendable {
        let results: [Book]?
        let error: String?
    }

    /// Semantic search using Edge Function
    public func searchSemantic(query: String) async throws -> SearchResponse {
        guard let url = URL(string: APIEndpoint.searchSemantic.urlString(baseURL: self.baseURL)) else {
            throw APIError.invalidResponse
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let body: [String: Any] = ["query": query]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let response = try await executeRequest(request, responseType: SemanticEdgeResponse.self)

        if let error = response.error {
            throw APIError.serverError(statusCode: 500, message: error, code: nil)
        }

        let items = response.results ?? []
        let searchResults = items.map { book in
            SearchResponse.SearchResult(libraryItem: book, matchKey: "title", matchText: book.media.metadata.title)
        }

        return SearchResponse(results: searchResults)
    }

    public struct ChapterAIInsights: Codable, Sendable {
        public let summary: String
        public let keyTakeaways: [String]
        public let mood: String?
    }

    private struct ChapterAIResponse: Codable, Sendable {
        let insights: ChapterAIInsights?
        let error: String?
    }

    /// Fetch AI insights & chapter summaries using Supabase Edge Function
    public func fetchChapterAIInsights(title: String, author: String?, chapterTitle: String, chapterIndex: Int?) async throws -> ChapterAIInsights {
        guard let url = URL(string: APIEndpoint.chapterAI.urlString(baseURL: self.baseURL)) else {
            throw APIError.invalidResponse
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        var body: [String: Any] = [
            "title": title,
            "chapterTitle": chapterTitle
        ]
        if let author = author, !author.isEmpty { body["author"] = author }
        if let idx = chapterIndex { body["chapterIndex"] = idx }

        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let response = try await executeRequest(request, responseType: ChapterAIResponse.self)
        if let error = response.error {
            throw APIError.serverError(statusCode: 500, message: error, code: nil)
        }
        guard let insights = response.insights else {
            throw APIError.invalidResponse
        }
        return insights
    }

    public struct BookAIInsights: Codable, Sendable {
        public let bookId: String
        public let title: String
        public let author: String?
        public let summary: String
        public let keyTakeaways: [String]
        public let mood: String
        public let themes: [String]
        public let isCached: Bool
    }

    /// Fetch compiled AI book insights persisted via dedicated Supabase Edge Function
    public func fetchBookAIInsights(bookId: String, title: String, author: String?) async throws -> BookAIInsights {
        guard let url = URL(string: APIEndpoint.bookAI.urlString(baseURL: self.baseURL)) else {
            throw APIError.invalidResponse
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        var body: [String: Any] = [
            "bookId": bookId,
            "title": title
        ]
        if let author = author, !author.isEmpty { body["author"] = author }

        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return try await executeRequest(request, responseType: BookAIInsights.self)
    }

    // MARK: - Bookmarks

    public func fetchBookmarks(libraryItemId: String) async throws -> [Bookmark] {
        guard let url = URL(string: APIEndpoint.getBookmarks(libraryItemId: libraryItemId).urlString(baseURL: self.baseURL)) else {
            throw APIError.invalidResponse
        }
        let request = URLRequest(url: url)
        let response = try await executeRequest(request, responseType: BookmarksResponse.self)
        return response.bookmarks
    }

    public struct BookmarkCreateRequest: Codable {
        let library_item_id: String
        let time_pos: Double
        let title: String?
        let note: String?

        public init(library_item_id: String, time_pos: Double, title: String? = nil, note: String? = nil) {
            self.library_item_id = library_item_id
            self.time_pos = time_pos
            self.title = title
            self.note = note
        }
    }

    public struct SingleBookmarkResponse: Codable {
        let bookmark: Bookmark
    }

    public func createBookmark(libraryItemId: String, timePos: Double, title: String? = nil, note: String? = nil) async throws -> Bookmark {
        guard let url = URL(string: APIEndpoint.createBookmark.urlString(baseURL: self.baseURL)) else {
            throw APIError.invalidResponse
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let payload = BookmarkCreateRequest(library_item_id: libraryItemId, time_pos: timePos, title: title, note: note)
        request.httpBody = try JSONEncoder().encode(payload)

        let response = try await executeRequest(request, responseType: SingleBookmarkResponse.self)
        return response.bookmark
    }

    public struct BookmarkUpdateRequest: Codable {
        let time_pos: Double?
        let title: String?
        let note: String?

        public init(time_pos: Double? = nil, title: String? = nil, note: String? = nil) {
            self.time_pos = time_pos
            self.title = title
            self.note = note
        }
    }

    public func updateBookmark(bookmarkId: String, title: String? = nil, note: String? = nil, timePos: Double? = nil) async throws -> Bookmark {
        guard let url = URL(string: APIEndpoint.updateBookmark(bookmarkId: bookmarkId).urlString(baseURL: self.baseURL)) else {
            throw APIError.invalidResponse
        }
        var request = URLRequest(url: url)
        request.httpMethod = "PATCH"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let payload = BookmarkUpdateRequest(time_pos: timePos, title: title, note: note)
        request.httpBody = try JSONEncoder().encode(payload)

        let response = try await executeRequest(request, responseType: SingleBookmarkResponse.self)
        return response.bookmark
    }

    public func deleteBookmark(bookmarkId: String) async throws {
        guard let url = URL(string: APIEndpoint.deleteBookmark(bookmarkId: bookmarkId).urlString(baseURL: self.baseURL)) else {
            throw APIError.invalidResponse
        }
        var request = URLRequest(url: url)
        request.httpMethod = "DELETE"
        _ = try await executeRequest(request, responseType: EmptyResponse.self)
    }

    // MARK: - Library Items

    /// Get single library item
    public func getLibraryItem(id: String) async throws -> Book {
        guard let url = URL(string: APIEndpoint.getItemDetails(id: id).urlString(baseURL: self.baseURL)) else {
            throw APIError.invalidResponse
        }
        let request = URLRequest(url: url)
        return try await executeRequest(request, responseType: Book.self)
    }
}
