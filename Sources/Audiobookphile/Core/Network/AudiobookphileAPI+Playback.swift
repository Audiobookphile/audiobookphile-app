//
//  AudiobookphileAPI+Playback.swift
//  Audiobookphile
//
//  Playback/progress/cover endpoints of AudiobookphileAPI, moved verbatim
//  into an extension to keep AudiobookphileAPI.swift under the SwiftLint
//  file_length limit. Signatures unchanged (Skip transpilation).
//

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// MARK: - AudiobookphileAPI extension
extension AudiobookphileAPI {
    // MARK: - Playback

    /// Start a playback session
    public func getDownloadManifest(libraryItemId: String) async throws -> DownloadManifest {
        guard let url = URL(string: APIEndpoint.downloadItem(libraryItemId: libraryItemId).urlString(baseURL: self.baseURL)) else {
            throw APIError.invalidResponse
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        
        return try await executeRequest(request, responseType: DownloadManifest.self)
    }

    public func startPlaybackSession(libraryItemId: String, episodeId: String? = nil) async throws -> PlaybackSession {
        var path = "/api/items/\(libraryItemId)/play"
        if let episodeId = episodeId {
            path = "/api/items/\(libraryItemId)/play/\(episodeId)"
        }

        guard let url = URL(string: APIEndpoint.custom(path: path).urlString(baseURL: self.baseURL)) else {
            throw APIError.invalidResponse
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 30

        let deviceInfo: [String: Any] = [
            "clientName": "Audiobookphile iOS (Native SKIP)",
            "deviceId": getDeviceId()
        ]
        let body: [String: Any] = [
            "deviceInfo": deviceInfo,
            "mediaPlayer": "SKIP-ExoPlayer",
            "forceDirectPlay": true
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        return try await executeRequest(request, responseType: PlaybackSession.self)
    }

    /// Sync playback progress — routes through executeRequest for automatic token refresh
    public func syncProgress(sessionId: String, episodeId: String? = nil, currentTime: TimeInterval, duration: TimeInterval, timeListened: TimeInterval = 0) async throws {
        guard let url = URL(string: APIEndpoint.syncSession(sessionId: sessionId).urlString(baseURL: self.baseURL)) else {
            throw APIError.invalidResponse
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let progress = duration > 0 ? currentTime / duration : 0
        var body: [String: Any] = [
            "currentTime": currentTime,
            "duration": duration,
            "progress": progress,
            "timeListened": timeListened
        ]
        if let episodeId = episodeId {
            body["episodeId"] = episodeId
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let _: EmptyResponse = try await executeRequest(request, responseType: EmptyResponse.self)
    }

    /// Bulk sync playback progress — routes through executeRequest for automatic token refresh
    public func bulkSyncProgress(items: [ProgressSyncQueueItem]) async throws -> [String] {
        guard !items.isEmpty else { return [] }

        guard let url = URL(string: APIEndpoint.bulkSyncSession.urlString(baseURL: self.baseURL)) else {
            throw APIError.invalidResponse
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let payloads = items.map { item -> [String: Any] in
            let progress = item.duration > 0 ? item.currentTime / item.duration : 0
            var body: [String: Any] = [
                "sessionId": item.sessionId,
                "currentTime": item.currentTime,
                "duration": item.duration,
                "progress": progress,
                "timeListened": item.timeListened
            ]
            if let episodeId = item.episodeId {
                body["episodeId"] = episodeId
            }
            return body
        }

        request.httpBody = try JSONSerialization.data(withJSONObject: payloads)

        let result: BulkSyncResponse = try await executeRequest(request, responseType: BulkSyncResponse.self)
        return result.syncedSessionIds ?? []
    }

    /// Close playback session — routes through executeRequest for automatic token refresh
    public func closePlaybackSession(sessionId: String, episodeId: String? = nil, currentTime: TimeInterval, duration: TimeInterval, timeListened: TimeInterval = 0) async throws {
        guard let url = URL(string: APIEndpoint.closeSession(sessionId: sessionId).urlString(baseURL: self.baseURL)) else {
            throw APIError.invalidResponse
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        var body: [String: Any] = [
            "currentTime": currentTime,
            "duration": duration,
            "timeListened": timeListened
        ]
        if let episodeId = episodeId {
            body["episodeId"] = episodeId
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let _: EmptyResponse = try await executeRequest(request, responseType: EmptyResponse.self)
    }

    // MARK: - Progress

    /// Get user media progress
    public func getUserProgress(libraryItemId: String, episodeId: String? = nil) async throws -> MediaProgress? {
        var path = "/api/me/progress/\(libraryItemId)"
        if let episodeId = episodeId {
            path += "/\(episodeId)"
        }

        guard let url = URL(string: APIEndpoint.custom(path: path).urlString(baseURL: self.baseURL)) else {
            throw APIError.invalidResponse
        }
        let request = URLRequest(url: url)

        do {
            return try await executeRequest(request, responseType: MediaProgress.self)
        } catch APIError.serverError(let statusCode, _, _) where statusCode == 404 {
            return nil
        }
    }

    /// Update user media progress (mark finished / reset)
    public func updateMediaProgress(libraryItemId: String, isFinished: Bool, episodeId: String? = nil, currentTime: TimeInterval? = nil) async throws {
        var path = "/api/me/progress/\(libraryItemId)"
        if let episodeId = episodeId {
            path += "/\(episodeId)"
        }

        guard let url = URL(string: APIEndpoint.custom(path: path).urlString(baseURL: self.baseURL)) else {
            throw APIError.invalidResponse
        }
        var request = URLRequest(url: url)
        request.httpMethod = "PATCH"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        var body: [String: Any] = ["isFinished": isFinished]
        if let episodeId = episodeId {
            body["episodeId"] = episodeId
        }
        if let currentTime = currentTime {
            body["currentTime"] = currentTime
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let _: EmptyResponse = try await executeRequest(request, responseType: EmptyResponse.self)
    }

    // MARK: - Cover Images

    /// Get cover image URL
    public func getCoverURL(itemId: String, width: Int = 400, updatedAt: Date? = nil) -> URL? {
        guard var components = URLComponents(string: APIEndpoint.getCover(itemId: itemId).urlString(baseURL: self.baseURL)) else {
            return nil
        }
        var queryItems = [
            URLQueryItem(name: "width", value: "\(width)"),
            URLQueryItem(name: "format", value: "jpeg"),
            URLQueryItem(name: "token", value: accessToken)
        ]

        if let updated = updatedAt {
            queryItems.append(URLQueryItem(name: "ts", value: "\(Int(updated.timeIntervalSince1970))"))
        } else {
            // Fallback cache buster if updatedAt isn't provided but we want to avoid stale broken redirects
            queryItems.append(URLQueryItem(name: "ts", value: "1"))
        }

        let anonKey = EnvironmentConfig.supabaseAnonKey
        if !anonKey.isEmpty {
            queryItems.append(URLQueryItem(name: "apikey", value: anonKey))
        }

        components.queryItems = queryItems
        return components.url
    }

    // MARK: - Helpers

    private func getDeviceId() -> String {
        if let deviceId = UserDefaults.standard.string(forKey: "absDeviceId") {
            return deviceId
        }
        let newId = UUID().uuidString
        UserDefaults.standard.set(newId, forKey: "absDeviceId")
        return newId
    }
}
