//
//  AudiobookphileAPI.swift
//  Audiobookphile
//
//  Complete cross-platform API client with token refresh, error handling, and secure storage.
//  Compatible with Swift 6.3 and Skip.
//

import Foundation
#if canImport(OSLog)
import OSLog
#endif
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
#if canImport(Security)
import Security
#endif
import Observation

// MARK: - API Client

public actor AudiobookphileAPI {
    public static let shared = AudiobookphileAPI()

    public var isAuthenticated = false
    public var currentUser: User?

    public var baseURL: String = ""
    public var accessToken: String = ""
    public var refreshToken: String = ""
    public var serverConnectionId: String = ""
    public var onTokenRefreshed: (@Sendable (String, String) -> Void)?

    public func setOnTokenRefreshed(_ callback: (@Sendable (String, String) -> Void)?) {
        self.onTokenRefreshed = callback
    }


    private let session: URLSession
    /// Production always notifies the backend on logout. Deterministic tests
    /// opt out so a stub host never receives a real fire-and-forget request.
    private let sendsRemoteLogout: Bool
    private var refreshTask: Task<Void, Error>?

    private let defaultDecoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            if container.decodeNil() {
                return Date(timeIntervalSince1970: 0)
            }
            if let timestamp = try? container.decode(Double.self) {
                if timestamp > 100_000_000_000 {
                    return Date(timeIntervalSince1970: timestamp / 1000.0)
                } else {
                    return Date(timeIntervalSince1970: timestamp)
                }
            }
            if let dateString = try? container.decode(String.self) {
                if let doubleVal = Double(dateString) {
                    if doubleVal > 100_000_000_000 {
                        return Date(timeIntervalSince1970: doubleVal / 1000.0)
                    } else {
                        return Date(timeIntervalSince1970: doubleVal)
                    }
                }
                let formatter = ISO8601DateFormatter()
                formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
                if let date = formatter.date(from: dateString) {
                    return date
                }
                formatter.formatOptions = [.withInternetDateTime]
                if let date = formatter.date(from: dateString) {
                    return date
                }
            }
            return Date(timeIntervalSince1970: 0)
        }
        return decoder
    }()

    private init() {
        self.session = URLSession(configuration: Self.makeDefaultConfiguration())
        self.sendsRemoteLogout = true
    }

    /// Seam for deterministic request/retry tests.
    init(session: URLSession, sendsRemoteLogout: Bool = true) {
        self.session = session
        self.sendsRemoteLogout = sendsRemoteLogout
    }

    private static func makeDefaultConfiguration() -> URLSessionConfiguration {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 60
        config.waitsForConnectivity = true
        config.httpShouldUsePipelining = true
        config.urlCache = URLCache(
            memoryCapacity: 64 * 1024 * 1024,
            diskCapacity: 500 * 1024 * 1024,
            diskPath: "audiobookphile_api_cache"
        )
        config.requestCachePolicy = .useProtocolCachePolicy
        return config
    }

    // MARK: - Configuration

    public func configure(serverURL: String, token: String, refreshToken: String = "", connectionId: String = "") {
        self.baseURL = serverURL.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        self.accessToken = token
        self.refreshToken = refreshToken
        self.serverConnectionId = connectionId
        self.isAuthenticated = !token.isEmpty
        if !token.isEmpty {
            self.onTokenRefreshed?(token, refreshToken)
        }
    }

    /// Fills in the base URL/token from a synchronously restored session so the
    /// very first cached-library refresh can hit the network before
    /// `AuthManager`'s async configure completes. A no-op once configured, so
    /// the later full configure (with refresh token) always wins.
    public func ensureConfigured(serverURL: String, token: String) {
        guard baseURL.isEmpty, !serverURL.isEmpty else { return }
        self.baseURL = serverURL.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        self.accessToken = token
        self.isAuthenticated = !token.isEmpty
    }

    /// Send a magic link sign-in email for the iOS client
    public func sendMagicLink(email: String, client: String = "ios", serverURL: String? = nil) async throws {
        if let serverURL {
            self.baseURL = serverURL.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        }
        guard let url = URL(string: APIEndpoint.custom(path: "/api/auth/magic-link").urlString(baseURL: baseURL)) else {
            throw APIError.invalidResponse
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let anonKey = EnvironmentConfig.supabaseAnonKey
        if !anonKey.isEmpty {
            request.setValue(anonKey, forHTTPHeaderField: "apikey")
        }

        let body: [String: String] = ["email": email, "client": client, "server": baseURL]
        request.httpBody = try JSONEncoder().encode(body)

        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw APIError.invalidResponse
        }
        guard (200...299).contains(httpResponse.statusCode) else {
            if let errorResponse = try? JSONDecoder().decode(APIErrorResponse.self, from: data), let msg = errorResponse.parsedMessage {
                throw APIError.serverError(statusCode: httpResponse.statusCode, message: msg, code: nil)
            }
            throw APIError.serverError(statusCode: httpResponse.statusCode, message: "Failed to send magic link", code: nil)
        }
    }

    // MARK: - Authentication

    /// Authenticate with username and password
    public func login(serverURL: String, username: String, password: String) async throws -> LoginResponse {
        self.baseURL = serverURL.trimmingCharacters(in: CharacterSet(charactersIn: "/"))

        guard let url = URL(string: APIEndpoint.login.urlString(baseURL: self.baseURL)) else {
            throw APIError.invalidResponse
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let anonKey = EnvironmentConfig.supabaseAnonKey
        if !anonKey.isEmpty {
            request.setValue(anonKey, forHTTPHeaderField: "apikey")
        }

        let body = ["username": username, "password": password]
        request.httpBody = try JSONEncoder().encode(body)

        let (data, response) = try await session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw APIError.invalidResponse
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            if let errorResponse = try? JSONDecoder().decode(APIErrorResponse.self, from: data), let msg = errorResponse.parsedMessage {
                if httpResponse.statusCode == 401 {
                    throw APIError.authenticationFailed
                }
                throw APIError.serverError(statusCode: httpResponse.statusCode, message: msg, code: errorResponse.error?.code)
            }
            if httpResponse.statusCode == 401 {
                throw APIError.authenticationFailed
            }
            throw APIError.serverError(statusCode: httpResponse.statusCode, message: "Unknown server error", code: nil)
        }

        let decoder = defaultDecoder
        let loginResponse = try decoder.decode(LoginResponse.self, from: data)

        if loginResponse.requires2FA == true {
            return loginResponse
        }

        guard let user = loginResponse.user else {
            throw APIError.invalidResponse
        }

        self.accessToken = user.token
        self.refreshToken = user.refreshToken ?? ""
        self.currentUser = user
        self.isAuthenticated = true

        // Save to Keychain/Secure preferences
        try KeychainManager.shared.saveCredentials(
            serverURL: baseURL,
            token: accessToken,
            refreshToken: refreshToken
        )

        return loginResponse
    }

    /// Complete 2FA challenge during login
    public func verify2FALogin(userId: String, tempToken: String, code: String, method: String? = nil) async throws -> LoginResponse {
        guard let url = URL(string: APIEndpoint.custom(path: "/api/auth/2fa/verify-login").urlString(baseURL: baseURL)) else {
            throw APIError.invalidResponse
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        var body: [String: String] = [
            "userId": userId,
            "tempToken": tempToken,
            "code": code
        ]
        if let method = method {
            body["method"] = method
        }
        request.httpBody = try JSONEncoder().encode(body)

        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw APIError.invalidResponse
        }
        guard (200...299).contains(httpResponse.statusCode) else {
            if let errorResponse = try? JSONDecoder().decode(APIErrorResponse.self, from: data), let msg = errorResponse.parsedMessage {
                throw APIError.serverError(statusCode: httpResponse.statusCode, message: msg, code: nil)
            }
            throw APIError.serverError(statusCode: httpResponse.statusCode, message: "Invalid 2FA code", code: nil)
        }

        let loginResponse = try defaultDecoder.decode(LoginResponse.self, from: data)
        guard let user = loginResponse.user else {
            throw APIError.invalidResponse
        }

        self.accessToken = user.token
        self.refreshToken = user.refreshToken ?? ""
        self.currentUser = user
        self.isAuthenticated = true

        try KeychainManager.shared.saveCredentials(
            serverURL: baseURL,
            token: accessToken,
            refreshToken: refreshToken
        )

        return loginResponse
    }

    /// Fetch 2FA status for the authenticated user
    public func get2FAStatus() async throws -> TwoFactorStatusResponse {
        return try await executeRequest(try createAuthRequest(path: "/api/auth/2fa/status", method: "GET"), responseType: TwoFactorStatusResponse.self)
    }

    /// Enroll in 2FA (generate secret and QR URI)
    public func enroll2FA() async throws -> TwoFactorEnrollResponse {
        return try await executeRequest(try createAuthRequest(path: "/api/auth/2fa/enroll", method: "POST"), responseType: TwoFactorEnrollResponse.self)
    }

    /// Verify code and activate 2FA
    public func verify2FA(code: String) async throws -> TwoFactorActionResponse {
        let body = try JSONEncoder().encode(["code": code])
        return try await executeRequest(try createAuthRequest(path: "/api/auth/2fa/verify", method: "POST", body: body), responseType: TwoFactorActionResponse.self)
    }

    /// Disable 2FA. Requires proof of ownership: a TOTP code, the PIN, or the
    /// account password (the backend accepts any one of the three).
    public func disable2FA(code: String = "", pinCode: String = "", password: String = "") async throws -> TwoFactorActionResponse {
        var body: [String: String] = [:]
        if !code.isEmpty {
            body["code"] = code
        }
        if !pinCode.isEmpty {
            body["pinCode"] = pinCode
        }
        if !password.isEmpty {
            body["password"] = password
        }
        let payload = body.isEmpty ? nil : try JSONEncoder().encode(body)
        return try await executeRequest(try createAuthRequest(path: "/api/auth/2fa/disable", method: "POST", body: payload), responseType: TwoFactorActionResponse.self)
    }

    /// Enroll PIN Code 2FA
    public func enroll2FAPin(pinCode: String) async throws -> TwoFactorActionResponse {
        let body = try JSONEncoder().encode(["pinCode": pinCode])
        return try await executeRequest(try createAuthRequest(path: "/api/auth/2fa/enroll-pin", method: "POST", body: body), responseType: TwoFactorActionResponse.self)
    }

    /// Enroll Biometric 2FA
    /// NOTE: Real passkey enrollment must go through WebAuthn (register/options
    /// + register/verify). This legacy flag-only endpoint is retained only for
    /// backward compatibility and is never called by the app.
    @available(*, deprecated, message: "Use webauthnRegisterOptions/webauthnRegisterVerify instead")
    public func enroll2FABiometric(deviceId: String) async throws -> TwoFactorActionResponse {
        let body = try JSONEncoder().encode(["deviceId": deviceId])
        return try await executeRequest(try createAuthRequest(path: "/api/auth/2fa/enroll-biometric", method: "POST", body: body), responseType: TwoFactorActionResponse.self)
    }

    /// Fetch WebAuthn passkey sign-in options (public, tempToken-scoped)
    public func webauthnLoginOptions(userId: String, tempToken: String) async throws -> WebAuthnLoginOptionsResponse {
        guard let url = URL(string: APIEndpoint.custom(path: "/api/auth/2fa/webauthn/login/options").urlString(baseURL: baseURL)) else {
            throw APIError.invalidResponse
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: String] = ["userId": userId, "tempToken": tempToken]
        request.httpBody = try JSONEncoder().encode(body)

        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw APIError.invalidResponse
        }
        guard (200...299).contains(httpResponse.statusCode) else {
            if let errorResponse = try? JSONDecoder().decode(APIErrorResponse.self, from: data), let msg = errorResponse.parsedMessage {
                throw APIError.serverError(statusCode: httpResponse.statusCode, message: msg, code: nil)
            }
            throw APIError.serverError(statusCode: httpResponse.statusCode, message: "Passkey sign-in is unavailable for this account", code: nil)
        }
        return try defaultDecoder.decode(WebAuthnLoginOptionsResponse.self, from: data)
    }

    /// Submit a WebAuthn assertion to complete 2FA sign-in (public, tempToken-scoped)
    public func webauthnLoginVerify(
        userId: String,
        tempToken: String,
        assertion: PasskeyAssertion
    ) async throws -> LoginResponse {
        guard let url = URL(string: APIEndpoint.custom(path: "/api/auth/2fa/webauthn/login/verify").urlString(baseURL: baseURL)) else {
            throw APIError.invalidResponse
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: String] = [
            "userId": userId,
            "tempToken": tempToken,
            "credentialId": assertion.credentialId,
            "clientDataJSON": assertion.clientDataJSON,
            "authenticatorData": assertion.authenticatorData,
            "signature": assertion.signature,
        ]
        request.httpBody = try JSONEncoder().encode(body)

        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw APIError.invalidResponse
        }
        guard (200...299).contains(httpResponse.statusCode) else {
            if let errorResponse = try? JSONDecoder().decode(APIErrorResponse.self, from: data), let msg = errorResponse.parsedMessage {
                throw APIError.serverError(statusCode: httpResponse.statusCode, message: msg, code: nil)
            }
            throw APIError.serverError(statusCode: httpResponse.statusCode, message: "Passkey verification failed", code: nil)
        }

        let loginResponse = try defaultDecoder.decode(LoginResponse.self, from: data)
        guard let user = loginResponse.user else {
            throw APIError.invalidResponse
        }

        self.accessToken = user.token
        self.refreshToken = user.refreshToken ?? ""
        self.currentUser = user
        self.isAuthenticated = true

        try KeychainManager.shared.saveCredentials(
            serverURL: baseURL,
            token: accessToken,
            refreshToken: refreshToken
        )

        return loginResponse
    }

    /// Fetch WebAuthn passkey registration options (requires session)
    public func webauthnRegisterOptions(excludeCredentialIds: [String] = []) async throws -> WebAuthnRegisterOptionsResponse {
        let body = excludeCredentialIds.isEmpty
            ? nil
            : try JSONEncoder().encode(["excludeCredentials": excludeCredentialIds])
        return try await executeRequest(
            try createAuthRequest(path: "/api/auth/2fa/webauthn/register/options", method: "POST", body: body),
            responseType: WebAuthnRegisterOptionsResponse.self
        )
    }

    /// Submit a WebAuthn registration attestation to enroll a passkey (requires session)
    public func webauthnRegisterVerify(
        registration: PasskeyRegistration,
        deviceName: String = "iOS Device"
    ) async throws -> WebAuthnActionResponse {
        let body = try JSONEncoder().encode([
            "id": registration.id,
            "clientDataJSON": registration.clientDataJSON,
            "attestationObject": registration.attestationObject,
            "deviceName": deviceName,
        ])
        return try await executeRequest(
            try createAuthRequest(path: "/api/auth/2fa/webauthn/register/verify", method: "POST", body: body),
            responseType: WebAuthnActionResponse.self
        )
    }

    private func createAuthRequest(path: String, method: String, body: Data? = nil) throws -> URLRequest {
        guard let url = URL(string: APIEndpoint.custom(path: path).urlString(baseURL: self.baseURL)) else {
            throw APIError.invalidResponse
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        if let body = body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = body
        }
        return request
    }

    public func logout() {
        // Notify backend to invalidate server-side session (fire-and-forget)
        if sendsRemoteLogout && !baseURL.isEmpty && !accessToken.isEmpty {
            let logoutURL = baseURL
            let token = accessToken
            let anonKey = EnvironmentConfig.supabaseAnonKey
            Task.detached {
                guard let url = URL(string: "\(logoutURL)/api/auth/logout") else { return }
                var request = URLRequest(url: url)
                request.httpMethod = "POST"
                request.timeoutInterval = 3
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
                if !anonKey.isEmpty {
                    request.setValue(anonKey, forHTTPHeaderField: "apikey")
                }
                _ = try? await URLSession.shared.data(for: request)
            }
        }

        accessToken = ""
        refreshToken = ""
        currentUser = nil
        isAuthenticated = false

        Task { @MainActor in
            AppState.shared.isAuthenticated = false
        }

        try? KeychainManager.shared.clearCredentials()
    }

    // MARK: - Token Refresh

    /// Refresh the access token using the refresh token
    /// Manually triggers a token refresh, usually called when returning to the foreground
    public func refreshTokensFromForeground() async throws {
        _ = try await refreshAccessToken()
    }

    private func refreshAccessToken() async throws {
        if let existingTask = refreshTask {
            logger.info("Awaiting existing token refresh task...")
            return try await existingTask.value
        }

        let task = Task<Void, Error> {
            try await self.performRefreshToken()
        }

        refreshTask = task
        defer { refreshTask = nil }
        return try await task.value
    }

    private func performRefreshToken() async throws {
        guard !self.refreshToken.isEmpty else {
            throw APIError.noRefreshToken
        }

        logger.info("Refreshing access token...")

        guard let url = URL(string: APIEndpoint.authRefresh.urlString(baseURL: self.baseURL)) else {
            throw APIError.invalidResponse
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(self.refreshToken, forHTTPHeaderField: "x-refresh-token")

        let anonKey = EnvironmentConfig.supabaseAnonKey
        if !anonKey.isEmpty {
            request.setValue(anonKey, forHTTPHeaderField: "apikey")
        }
        request.httpBody = "{}".data(using: .utf8)

        let (data, response) = try await self.session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw APIError.invalidResponse
        }

        if (400...403).contains(httpResponse.statusCode) {
            throw APIError.authenticationFailed
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            throw APIError.serverError(statusCode: httpResponse.statusCode, message: "Token refresh failed", code: nil)
        }

        let decoder = defaultDecoder
        let refreshResponse = try decoder.decode(LoginResponse.self, from: data)

        guard let user = refreshResponse.user else {
            throw APIError.invalidResponse
        }
        self.accessToken = user.token
        // Preserve the existing refresh token if the backend returns nil.
        // The /authorize endpoint returns null when the JWT is still valid
        // and no rotation occurred — discarding it here was causing the iOS
        // client to lose its refresh token and force re-login next session.
        if let newRefreshToken = user.refreshToken, !newRefreshToken.isEmpty {
            self.refreshToken = newRefreshToken
        }

        // Update Keychain/Secure preferences
        try? KeychainManager.shared.saveCredentials(
            serverURL: self.baseURL,
            token: self.accessToken,
            refreshToken: self.refreshToken
        )
        self.onTokenRefreshed?(self.accessToken, self.refreshToken)
        logger.info("Token refreshed successfully")
    }

    // MARK: - Request Execution

    /// Execute an authenticated request with automatic token refresh
    /// Dispatches a request through the shared token-refresh/retry pipeline.
    /// `internal` (not `private`): shared with the AudiobookphileAPI extension files.
    func executeRequest<T: Decodable>(_ request: URLRequest, responseType: T.Type, isRetry: Bool = false) async throws -> T {
        var authRequest = request
        authRequest.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        authRequest.setValue("Audiobookphile/2026.1 (Apple)", forHTTPHeaderField: "User-Agent")
        authRequest.setValue("2026.07.24", forHTTPHeaderField: "X-App-Version")

        let anonKey = EnvironmentConfig.supabaseAnonKey
        if !anonKey.isEmpty {
            authRequest.setValue(anonKey, forHTTPHeaderField: "apikey")
        }

        var attempts = 0
        let maxAttempts = isRetry ? 1 : 3

        while true {
            attempts += 1
            do {
                if Task.isCancelled {
                    throw CancellationError()
                }
                let (data, response) = try await session.data(for: authRequest)

                guard let httpResponse = response as? HTTPURLResponse else {
                    throw APIError.invalidResponse
                }

                // Handle 401 or 403 - try token refresh
                if httpResponse.statusCode == 401 || httpResponse.statusCode == 403 {
                    if isRetry {
                        if httpResponse.statusCode == 401 {
                            logout()
                            throw APIError.sessionExpired
                        } else {
                            throw APIError.serverError(statusCode: 403, message: "Forbidden", code: nil)
                        }
                    }
                    return try await handleUnauthorized(originalRequest: request, responseType: responseType)
                }

                // If 5xx server error, attempt retry with jittered backoff
                if (500...599).contains(httpResponse.statusCode) && attempts < maxAttempts {
                    try await Task.sleep(nanoseconds: retryDelay(forAttempt: attempts))
                    continue
                }

                guard (200...299).contains(httpResponse.statusCode) else {
                    if let errorResponse = try? JSONDecoder().decode(APIErrorResponse.self, from: data), let msg = errorResponse.parsedMessage {
                        throw APIError.serverError(statusCode: httpResponse.statusCode, message: msg, code: errorResponse.error?.code)
                    }
                    throw APIError.serverError(statusCode: httpResponse.statusCode, message: "Unknown server error", code: nil)
                }

                return try defaultDecoder.decode(T.self, from: data)
            } catch let error as APIError {
                throw error
            } catch {
                // Cancellation is the caller's intent, not a transient network
                // failure: never retry it, wrap it, or leave it sleeping in a
                // backoff after the view that started the request went away.
                if isCancellation(error) || Task.isCancelled {
                    throw CancellationError()
                }
                if attempts < maxAttempts {
                    try await Task.sleep(nanoseconds: retryDelay(forAttempt: attempts))
                    continue
                }
                throw APIError.networkError(underlying: error)
            }
        }
    }

    private nonisolated func isCancellation(_ error: Error) -> Bool {
        if error is CancellationError { return true }
        let nsError = error as NSError
        return nsError.domain == NSURLErrorDomain && nsError.code == -999
    }

    /// Full-jitter exponential backoff (AWS recommendation): random in
    /// [0, base] where base doubles per attempt (0.5s, 1s, 2s). Jitter avoids
    /// retry-stampedes of concurrent requests, and the tighter budget
    /// (3 attempts vs the previous 4 × 1/2/4s) bounds the worst-case wait
    /// (~33s incl. timeouts) instead of ~47s.
    private func retryDelay(forAttempt attempt: Int) -> UInt64 {
        let base = 0.5 * pow(2.0, Double(attempt - 1))
        return UInt64(Double.random(in: 0...base) * 1_000_000_000)
    }

    /// Handle 401 unauthorized - refresh token and retry
    private func handleUnauthorized<T: Decodable>(originalRequest: URLRequest, responseType: T.Type) async throws -> T {
        do {
            try await refreshAccessToken()
            // Retry original request with new token
            return try await executeRequest(originalRequest, responseType: responseType, isRetry: true)
        } catch APIError.authenticationFailed, APIError.invalidResponse, APIError.noRefreshToken {
            // Refresh explicitly rejected or impossible - logout
            logout()
            throw APIError.sessionExpired
        } catch {
            if isCancellation(error) || Task.isCancelled {
                throw CancellationError()
            }
            // Other errors (e.g. network offline) - propagate error without logging out
            throw error
        }
    }

}
