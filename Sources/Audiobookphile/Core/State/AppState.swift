//
//  AppState.swift
//  Audiobookphile
//
//  Shared application state, compatible with Swift 6.3 and Skip.
//

import Foundation
import Observation
import SkipFuse
import SwiftUI

@Observable
@MainActor
public class AppState {
    public static let shared = AppState()

    public var isAuthenticated = false
    public var isLoading = true
    public var currentUser: User?
    public var requires2FAChallenge = false
    public var pending2FAUserId: String?
    public var pending2FATempToken: String?
    public var pending2FAServerURL: String?
    public var pending2FAMethods: TwoFactorMethodsMap?
    public var selectedLibraryId: String?
    public var navigation = NavigationState.shared

    // Real API loaded libraries
    public var libraries: [Library] = []
    public var currentLibraryId: String?

    // Global settings loaded from Supabase
    public var settings = AppSettings()

    public var serverURL: String = ""
    public var pendingUsername: String?
    public var pendingPassword: String?
    public var token: String = ""

    @ObservationIgnored private let preferencesSyncQueue: PreferencesSyncQueue
    @ObservationIgnored private let userCacheWriter: CacheSnapshotWriter<User>
    @ObservationIgnored private let preferencesCacheWriter: CacheSnapshotWriter<AppSettings>
    @ObservationIgnored private var preferencesHydration = HydrationRevision()

    public var currentLibrary: Library? {
        libraries.first { $0.id == currentLibraryId } ?? libraries.first
    }

    public init() {
        // Assigned in init rather than as stored-property default arguments:
        // property initializers on an @Observable @MainActor class cannot host
        // a @Sendable closure passed to another @MainActor initializer.
        self.preferencesSyncQueue = PreferencesSyncQueue { @Sendable settings in
            _ = try await AudiobookphileAPI.shared.updatePreferences(settings)
        }
        self.userCacheWriter = CacheSnapshotWriter<User> { @Sendable user, key in
            await LocalCacheService.shared.save(user, forKey: key)
        }
        self.preferencesCacheWriter = CacheSnapshotWriter<AppSettings> { @Sendable settings, key in
            await LocalCacheService.shared.save(settings, forKey: key)
        }
        restoreCachedSession()
        Task {
            await checkAuthentication()
        }
    }

    /// Synchronous cold-start fast path. Restoring the last library id and the
    /// keychain session before the first render lets the cached library paint
    /// on frame one instead of waiting for AuthManager's async hops or for
    /// `fetchLibraries()` to answer over the network. `checkAuthentication()`
    /// still runs right after and reconciles everything (including logging out
    /// an unsupported server or a rejected refresh token).
    private func restoreCachedSession() {
        if let storedLibraryId = UserDefaults.standard.string(forKey: StorageKeys.lastLibraryId),
           !storedLibraryId.isEmpty {
            currentLibraryId = storedLibraryId
        }

        if let credentials = try? KeychainManager.shared.loadCredentials(),
           AppState.isSupportedServerURL(credentials.serverURL) {
            serverURL = credentials.serverURL
            token = credentials.token
            isAuthenticated = true
            isLoading = false

            // Restore the last-known library list and preferences from disk so
            // the library selector and theme are right on frame one, without
            // waiting for the hydration requests.
            if let cachedLibraries = LocalCacheService.shared.loadSync(
                forKey: AppState.librariesCacheKey(serverURL: credentials.serverURL),
                as: [Library].self
            ), !cachedLibraries.isEmpty {
                libraries = cachedLibraries
            }
            if let cachedSettings = LocalCacheService.shared.loadSync(
                forKey: AppState.preferencesCacheKey(serverURL: credentials.serverURL),
                as: AppSettings.self
            ) {
                settings = cachedSettings
            }
            if let cachedUser = LocalCacheService.shared.loadSync(
                forKey: AppState.userCacheKey(serverURL: credentials.serverURL),
                as: User.self
            ) {
                currentUser = cachedUser
            }
        }
    }

    nonisolated static func userCacheKey(serverURL: String) -> String {
        "user_\(coverCacheHash(serverURL.isEmpty ? "default" : serverURL))"
    }

    public func persistCurrentUser() {
        guard let user = currentUser else { return }
        let key = AppState.userCacheKey(serverURL: serverURL)
        userCacheWriter.submit(user, forKey: key)
    }

    nonisolated static func librariesCacheKey(serverURL: String) -> String {
        "libraries_\(coverCacheHash(serverURL.isEmpty ? "default" : serverURL))"
    }

    nonisolated static func preferencesCacheKey(serverURL: String) -> String {
        "preferences_\(coverCacheHash(serverURL.isEmpty ? "default" : serverURL))"
    }

    /// Persists the current settings so the next cold start paints the right
    /// theme/jump values immediately.
    public func persistPreferences() {
        let key = AppState.preferencesCacheKey(serverURL: serverURL)
        preferencesCacheWriter.submit(settings, forKey: key)
    }

    /// Revision token captured before an async preferences fetch. Pass it back
    /// to `applyHydratedPreferences` so a slow response cannot overwrite a
    /// setting the user changed while the request was in flight.
    func currentPreferencesRevision() -> Int {
        preferencesHydration.value
    }

    /// Applies fetched preferences only if no local edit invalidated the
    /// snapshot. Returns whether the snapshot was applied.
    @discardableResult
    func applyHydratedPreferences(_ fetched: AppSettings, ifUnchangedSince revision: Int) -> Bool {
        guard preferencesHydration.accepts(snapshot: revision) else { return false }
        settings = fetched
        persistPreferences()
        return true
    }

    /// Invalidates in-flight preference hydration and drops queued cache
    /// snapshots so sign-out cannot be undone by late network or cache work.
    func prepareForLogout() {
        preferencesHydration.invalidate()
        userCacheWriter.discardPending()
        preferencesCacheWriter.discardPending()
    }

    /// Canonical server domains: audiobookphile.app; supabase.co (direct) and
    /// vercel.app (legacy) remain valid.
    public static func isSupportedServerURL(_ url: String) -> Bool {
        url.contains("supabase.co") || url.contains("vercel.app") || url.contains("audiobookphile.app")
    }

        public func checkAuthentication() async {
        await AuthManager.shared.checkAuthentication(appState: self)
    }

    /// Called when the app returns to foreground (ScenePhase.active / onResume).
    /// Silently refreshes the access token if it's likely expired without
    /// disrupting the UI or showing the login screen for transient errors.
        public func refreshSessionIfNeeded() async {
        await AuthManager.shared.refreshSessionIfNeeded(appState: self)
    }

    public func fetchLibraries() async {
        do {
            let fetched = try await AudiobookphileAPI.shared.getLibraries()
            self.libraries = fetched
            if !fetched.isEmpty {
                await LocalCacheService.shared.save(fetched, forKey: AppState.librariesCacheKey(serverURL: self.serverURL))
            }
            
            // Validate that currentLibraryId still exists in the fetched libraries
            if let libId = self.currentLibraryId, !fetched.contains(where: { $0.id == libId }) {
                self.currentLibraryId = nil
            }
            
            if self.currentLibraryId == nil {
                self.currentLibraryId = fetched.first?.id
            }
            // Persist selected library for next launch
            if let libId = self.currentLibraryId {
                UserDefaults.standard.set(libId, forKey: StorageKeys.lastLibraryId)
            }
            print("[AppState] Successfully fetched \(fetched.count) libraries.")
        } catch {
            print("[AppState] Failed to fetch libraries: \(error)")
            // If unauthorized/authenticated failed, log out
            if let apiError = error as? APIError {
                switch apiError {
                case .authenticationFailed, .sessionExpired:
                    logout()
                case .serverError(let statusCode, _, let code):
                    if statusCode == 401 || code == "UNAUTHORIZED" {
                        logout()
                    }
                default:
                    break
                }
            }
        }
    }

        public func login(serverURL: String, username: String, password: String) async throws {
        try await AuthManager.shared.login(serverURL: serverURL, username: username, password: password, appState: self)
    }

        public func verify2FAChallenge(code: String, method: String? = nil) async throws {
        try await AuthManager.shared.verify2FAChallenge(code: code, method: method, appState: self)
    }

        public func verify2FAPasskey() async throws {
        try await AuthManager.shared.verify2FAPasskey(appState: self)
    }

        public func cancel2FAChallenge() {
        self.requires2FAChallenge = false
        self.pending2FAUserId = nil
        self.pending2FATempToken = nil
        self.pending2FAServerURL = nil
        self.pending2FAMethods = nil
    }

        public func logout() {
        AuthManager.shared.logout(appState: self)
    }

    public func deleteAccount() async throws {
        guard let user = currentUser else { return }
        try await AudiobookphileAPI.shared.deleteAccount(userId: user.id)
        logout()
    }

    public func updateSettings(_ newSettings: AppSettings) {
        preferencesHydration.invalidate()
        self.settings = newSettings
        DesignTokens.Haptics.isEnabled = newSettings.hapticsEnabled
        persistPreferences()
        preferencesSyncQueue.enqueue(newSettings)
    }

    public func getCoverURL(itemId: String, width: Int = 400, updatedAt: Date? = nil) -> URL? {
        guard !serverURL.isEmpty else { return nil }

        let endpoint = APIEndpoint.getCover(itemId: itemId).urlString(baseURL: serverURL)
        guard var components = URLComponents(string: endpoint) else { return nil }

        var queryItems = [
            URLQueryItem(name: "width", value: "\(width)"),
            URLQueryItem(name: "format", value: "jpeg"),
            URLQueryItem(name: "token", value: token)
        ]

        if let updated = updatedAt {
            queryItems.append(URLQueryItem(name: "ts", value: "\(Int(updated.timeIntervalSince1970))"))
        } else {
            queryItems.append(URLQueryItem(name: "ts", value: "1"))
        }

        let anonKey = EnvironmentConfig.supabaseAnonKey
        if !anonKey.isEmpty {
            queryItems.append(URLQueryItem(name: "apikey", value: anonKey))
        }

        components.queryItems = queryItems
        return components.url
    }

    public func getAuthorImageURL(authorId: String, updatedAt: Date? = nil) -> URL? {
        guard !serverURL.isEmpty else { return nil }

        let endpoint = APIEndpoint.getAuthor(authorId: authorId).urlString(baseURL: serverURL)
        // Add /image suffix since APIEndpoint.getAuthor returns the author details endpoint
        let imageEndpoint = "\(endpoint)/image"
        guard var components = URLComponents(string: imageEndpoint) else { return nil }

        var queryItems = [URLQueryItem]()

        if let updated = updatedAt {
            queryItems.append(URLQueryItem(name: "ts", value: "\(Int(updated.timeIntervalSince1970))"))
        } else {
            queryItems.append(URLQueryItem(name: "ts", value: "1"))
        }

        let anonKey = EnvironmentConfig.supabaseAnonKey
        if !anonKey.isEmpty {
            queryItems.append(URLQueryItem(name: "apikey", value: anonKey))
        }

        components.queryItems = queryItems
        return components.url
    }
}
