//
//  AudiobookphileAPI+Discovery.swift
//  Audiobookphile
//
//  Preferences/stats/collections/series/playlists/search-history endpoints
//  of AudiobookphileAPI, moved verbatim into an extension to keep
//  AudiobookphileAPI.swift under the SwiftLint file_length limit.
//  Signatures unchanged (Skip transpilation).
//

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// MARK: - AudiobookphileAPI extension
extension AudiobookphileAPI {
    // MARK: - Preferences

    public struct PreferencesResponse: Codable, Sendable {
        public let preferences: AppSettings?
    }

    public func getPreferences() async throws -> AppSettings {
        guard let url = URL(string: APIEndpoint.getPreferences.urlString(baseURL: self.baseURL)) else {
            throw APIError.invalidResponse
        }

        let request = URLRequest(url: url)

        let response = try await executeRequest(request, responseType: PreferencesResponse.self)
        return response.preferences ?? AppSettings()
    }

    public func updatePreferences(_ settings: AppSettings) async throws -> AppSettings {
        guard let url = URL(string: APIEndpoint.getPreferences.urlString(baseURL: self.baseURL)) else {
            throw APIError.invalidResponse
        }

        var request = URLRequest(url: url)
        request.httpMethod = "PATCH"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let encoder = JSONEncoder()
        request.httpBody = try encoder.encode(settings)

        let response = try await executeRequest(request, responseType: PreferencesResponse.self)
        return response.preferences ?? settings
    }

    // MARK: - Library Stats

    /// Get library statistics (total items, duration, authors, genres, etc.)
    public func getLibraryStats(libraryId: String) async throws -> LibraryStats {
        guard let url = URL(string: APIEndpoint.getLibraryStats(libraryId: libraryId).urlString(baseURL: self.baseURL)) else {
            throw APIError.invalidResponse
        }
        let request = URLRequest(url: url)
        return try await executeRequest(request, responseType: LibraryStats.self)
    }

    // MARK: - Authors

    /// Get paginated authors for a library
    public func getLibraryAuthors(libraryId: String, limit: Int = 24, page: Int = 0, sort: String = "name", desc: Bool = false) async throws -> AuthorsResponse {
        guard var components = URLComponents(string: APIEndpoint.getAuthors(libraryId: libraryId).urlString(baseURL: self.baseURL)) else {
            throw APIError.invalidResponse
        }
        components.queryItems = [
            URLQueryItem(name: "limit", value: "\(limit)"),
            URLQueryItem(name: "page", value: "\(page)"),
            URLQueryItem(name: "sort", value: sort),
            URLQueryItem(name: "desc", value: desc ? "1" : "0")
        ]
        guard let url = components.url else { throw APIError.invalidResponse }
        let request = URLRequest(url: url)
        return try await executeRequest(request, responseType: AuthorsResponse.self)
    }

    /// Get a single author with their books
    public func getAuthorDetail(authorId: String) async throws -> AuthorSummary {
        guard let url = URL(string: APIEndpoint.getAuthor(authorId: authorId).urlString(baseURL: self.baseURL)) else {
            throw APIError.invalidResponse
        }
        let request = URLRequest(url: url)
        return try await executeRequest(request, responseType: AuthorSummary.self)
    }

    // MARK: - Series

    /// Get paginated series for a library
    public func getLibrarySeries(libraryId: String, limit: Int = 24, page: Int = 0, sort: String = "name", desc: Bool = false) async throws -> SeriesResponse {
        guard var components = URLComponents(string: APIEndpoint.getSeries(libraryId: libraryId).urlString(baseURL: self.baseURL)) else {
            throw APIError.invalidResponse
        }
        components.queryItems = [
            URLQueryItem(name: "limit", value: "\(limit)"),
            URLQueryItem(name: "page", value: "\(page)"),
            URLQueryItem(name: "sort", value: sort),
            URLQueryItem(name: "desc", value: desc ? "1" : "0")
        ]
        guard let url = components.url else { throw APIError.invalidResponse }
        let request = URLRequest(url: url)
        return try await executeRequest(request, responseType: SeriesResponse.self)
    }

    // MARK: - Collections

    /// Get paginated collections for a library
    public func getLibraryCollections(libraryId: String, limit: Int = 24, page: Int = 0, sort: String = "name", desc: Bool = false) async throws -> CollectionsResponse {
        guard var components = URLComponents(string: APIEndpoint.getCollections(libraryId: libraryId).urlString(baseURL: self.baseURL)) else {
            throw APIError.invalidResponse
        }
        components.queryItems = [
            URLQueryItem(name: "limit", value: "\(limit)"),
            URLQueryItem(name: "page", value: "\(page)"),
            URLQueryItem(name: "sort", value: sort),
            URLQueryItem(name: "desc", value: desc ? "1" : "0")
        ]
        guard let url = components.url else { throw APIError.invalidResponse }
        let request = URLRequest(url: url)
        return try await executeRequest(request, responseType: CollectionsResponse.self)
    }

    // MARK: - Playlists

    /// Get paginated playlists for a library
    public func getLibraryPlaylists(libraryId: String, limit: Int = 24, page: Int = 0, sort: String = "name", desc: Bool = false) async throws -> PlaylistsResponse {
        guard var components = URLComponents(string: APIEndpoint.getPlaylists(libraryId: libraryId).urlString(baseURL: self.baseURL)) else {
            throw APIError.invalidResponse
        }
        components.queryItems = [
            URLQueryItem(name: "limit", value: "\(limit)"),
            URLQueryItem(name: "page", value: "\(page)"),
            URLQueryItem(name: "sort", value: sort),
            URLQueryItem(name: "desc", value: desc ? "1" : "0")
        ]
        guard let url = components.url else { throw APIError.invalidResponse }
        let request = URLRequest(url: url)
        return try await executeRequest(request, responseType: PlaylistsResponse.self)
    }

    // MARK: - Match All

    /// Trigger metadata matching for all items in a library (runs in background)
    public func triggerMatchAll(libraryId: String) async throws {
        guard let url = URL(string: APIEndpoint.matchAll(libraryId: libraryId).urlString(baseURL: self.baseURL)) else {
            throw APIError.invalidResponse
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        let _: EmptyResponse = try await executeRequest(request, responseType: EmptyResponse.self)
    }

    public func getUserStats() async throws -> UserStatsData {
        guard let url = URL(string: APIEndpoint.getMeStats.urlString(baseURL: self.baseURL)) else {
            throw APIError.invalidResponse
        }
        let request = URLRequest(url: url)
        return try await executeRequest(request, responseType: UserStatsData.self)
    }

    /// Per-user storage usage vs the 1 GB free allowance.
    public struct StorageUsage: Codable, Sendable, Hashable {
        public let usedBytes: Double
        public let quotaBytes: Double
        public let remainingBytes: Double
        public let usedRatio: Double
        public let isOver: Bool
    }

    public func getMyStorage() async throws -> StorageUsage {
        guard let url = URL(string: APIEndpoint.getMyStorage.urlString(baseURL: self.baseURL)) else {
            throw APIError.invalidResponse
        }
        let request = URLRequest(url: url)
        return try await executeRequest(request, responseType: StorageUsage.self)
    }

    /// Stripe Checkout session for the paid storage plan.
    public struct BillingCheckout: Codable, Sendable, Hashable {
        public let url: String
        public let id: String?
    }

    public func createBillingCheckout() async throws -> BillingCheckout {
        guard let url = URL(string: APIEndpoint.billingCheckout.urlString(baseURL: self.baseURL)) else {
            throw APIError.invalidResponse
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        return try await executeRequest(request, responseType: BillingCheckout.self)
    }

    public func getCurrentUserProfile() async throws -> User {
        guard let url = URL(string: APIEndpoint.getMe.urlString(baseURL: self.baseURL)) else {
            throw APIError.invalidResponse
        }
        let request = URLRequest(url: url)
        let res: LoginResponse = try await executeRequest(request, responseType: LoginResponse.self)
        guard let user = res.user else {
            throw APIError.invalidResponse
        }
        return user
    }

    public func deleteAccount(userId: String) async throws {
        guard let url = URL(string: APIEndpoint.deleteAccount(userId: userId).urlString(baseURL: self.baseURL)) else {
            throw APIError.invalidResponse
        }
        var request = URLRequest(url: url)
        request.httpMethod = "DELETE"
        _ = try await executeRequest(request, responseType: EmptyResponse.self)
    }

    public func getSimilarItems(itemId: String) async throws -> [Book] {
        guard let url = URL(string: APIEndpoint.getSimilarItems(itemId: itemId).urlString(baseURL: self.baseURL)) else {
            throw APIError.invalidResponse
        }
        let request = URLRequest(url: url)
        let res: SimilarItemsResponse = try await executeRequest(request, responseType: SimilarItemsResponse.self)
        return res.similarItems
    }

    // MARK: - Search History

    public func fetchSearchHistory() async throws -> [SearchHistoryItem] {
        guard let url = URL(string: APIEndpoint.getSearchHistory.urlString(baseURL: self.baseURL)) else {
            throw APIError.invalidResponse
        }
        let request = URLRequest(url: url)
        let response = try await executeRequest(request, responseType: [SearchHistoryItem].self)
        return response
    }

    public func addSearchHistory(query: String) async throws -> SearchHistoryItem {
        guard let url = URL(string: APIEndpoint.getSearchHistory.urlString(baseURL: self.baseURL)) else {
            throw APIError.invalidResponse
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let body = ["query": query]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        return try await executeRequest(request, responseType: SearchHistoryItem.self)
    }

    public func clearSearchHistory() async throws {
        guard let url = URL(string: APIEndpoint.getSearchHistory.urlString(baseURL: self.baseURL)) else {
            throw APIError.invalidResponse
        }
        var request = URLRequest(url: url)
        request.httpMethod = "DELETE"
        _ = try await executeRequest(request, responseType: EmptyResponse.self)
    }

    // MARK: - Admin: Invite User

    /// Invite a new user by email (admin only).
    /// Calls `POST /api/auth/invite` with the current access token.
    public func inviteUser(email: String, username: String? = nil, userType: String = "user") async throws -> InviteUserResponse {
        guard let url = URL(string: APIEndpoint.authInvite.urlString(baseURL: self.baseURL)) else {
            throw APIError.invalidResponse
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        var body: [String: String] = ["email": email, "userType": userType]
        if let username, !username.isEmpty {
            body["username"] = username
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        return try await executeRequest(request, responseType: InviteUserResponse.self)
    }
}
