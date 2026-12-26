//
//  KeychainManager.swift
//  Audiobookphile
//
//  Secure credential storage, extracted verbatim from AudiobookphileAPI.swift.
//

import Foundation
#if canImport(Security)
import Security
#endif
// MARK: - Keychain Manager

public final class KeychainManager: Sendable {
    public static let shared = KeychainManager()
    private init() {}

    // Process-wide cache: AppState.init restores the session synchronously and
    // AuthManager then asks again a few milliseconds later. Serving the second
    // lookup from memory removes a redundant Keychain round trip from launch.
    struct CachedCredentials: Sendable {
        let serverURL: String
        let token: String
        let refreshToken: Swift.String
    }
    private static let cacheLock = NSLock()
    nonisolated(unsafe) private static var cachedCredentials: CachedCredentials?

    private static func cached() -> CachedCredentials? {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        return cachedCredentials
    }

    private static func storeCache(_ value: CachedCredentials) {
        cacheLock.lock()
        cachedCredentials = value
        cacheLock.unlock()
    }

    private static func clearCache() {
        cacheLock.lock()
        cachedCredentials = nil
        cacheLock.unlock()
    }

    private let serverURLKey = "abp_serverURL"
    private let tokenKey = "abp_token"
    private let refreshTokenKey = "abp_refreshToken"

    public func saveCredentials(serverURL: String, token: String, refreshToken: String) throws {
        #if !SKIP && !os(Android)
        // iOS Keychain Implementation
        // kSecAttrAccessibleAfterFirstUnlock ensures credentials survive device
        // lock/restart cycles. Without this, the default "WhenUnlocked" policy
        // makes credentials unreachable after a device restart until the user
        // unlocks the phone — causing the app to show the login screen.
        let credentials = [
            "serverURL": serverURL,
            "token": token,
            "refreshToken": refreshToken
        ]
        let data = try JSONEncoder().encode(credentials)

        let deleteQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.audiobookphile.native",
            kSecAttrAccount as String: "credentials"
        ]
        SecItemDelete(deleteQuery as CFDictionary)

        var addQuery = deleteQuery
        addQuery[kSecValueData as String] = data
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        let status = SecItemAdd(addQuery as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw KeychainError.saveFailed
        }
        KeychainManager.storeCache(KeychainManager.CachedCredentials(serverURL: serverURL, token: token, refreshToken: refreshToken))
        #else
        // Android: plain SharedPreferences, via Skip's AndroidUserDefaults.
        //
        // NOT secure storage. Skip 1.9.10 exposes no KeyStore or
        // EncryptedSharedPreferences bridge, so `UserDefaults.standard` lands in an
        // unencrypted XML file inside app storage, which is included in Android
        // auto-backup and readable by anything with app-data access. The access
        // and refresh tokens are written here, so on a rooted device or a restored
        // backup they are recoverable, and a refresh token is a long-lived
        // credential.
        //
        // The risk is currently bounded rather than absent: Android playback is a
        // no-op shell in this repo (AudioPlayerEngine has no Media3/ExoPlayer
        // binding and initializePlayer is a no-op under SKIP), so Android cannot
        // reach a streaming URL. The exposure grows the moment playback lands.
        //
        // The fix is a Skip platform bridge over the Android KeyStore, not a
        // change here -- there is no secure API to call from Swift. Until that
        // exists, do not treat this store as safe, and keep the token out of
        // anything that leaves the device.
        UserDefaults.standard.set(serverURL, forKey: serverURLKey)
        UserDefaults.standard.set(token, forKey: tokenKey)
        UserDefaults.standard.set(refreshToken, forKey: refreshTokenKey)
        KeychainManager.storeCache(KeychainManager.CachedCredentials(serverURL: serverURL, token: token, refreshToken: refreshToken))
        #endif
    }

    public func loadCredentials() throws -> (serverURL: String, token: String, refreshToken: String)? {
        if let cached = KeychainManager.cached() {
            return (cached.serverURL, cached.token, cached.refreshToken)
        }
        #if !SKIP && !os(Android)
        // iOS Keychain Retrieval
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.audiobookphile.native",
            kSecAttrAccount as String: "credentials",
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)

        guard status == errSecSuccess,
              let data = result as? Data,
              let credentials = try? JSONDecoder().decode([String: String].self, from: data),
              let serverURL = credentials["serverURL"],
              let token = credentials["token"] else {
            return nil
        }

        let resolved = KeychainManager.CachedCredentials(serverURL: serverURL, token: token, refreshToken: credentials["refreshToken"] ?? "")
        KeychainManager.storeCache(resolved)
        return (resolved.serverURL, resolved.token, resolved.refreshToken)
        #else
        // Plain SharedPreferences -- see the note on the write path above for why
        // this is not secure storage and what has to change.
        guard let serverURL = UserDefaults.standard.string(forKey: serverURLKey),
              let token = UserDefaults.standard.string(forKey: tokenKey) else {
            return nil
        }
        let refreshToken = UserDefaults.standard.string(forKey: refreshTokenKey) ?? ""
        let resolved = KeychainManager.CachedCredentials(serverURL: serverURL, token: token, refreshToken: refreshToken)
        KeychainManager.storeCache(resolved)
        return (resolved.serverURL, resolved.token, resolved.refreshToken)
        #endif
    }

    public func clearCredentials() throws {
        #if !SKIP && !os(Android)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.audiobookphile.native",
            kSecAttrAccount as String: "credentials"
        ]
        SecItemDelete(query as CFDictionary)
        #else
        UserDefaults.standard.removeObject(forKey: serverURLKey)
        UserDefaults.standard.removeObject(forKey: tokenKey)
        UserDefaults.standard.removeObject(forKey: refreshTokenKey)
        #endif
        KeychainManager.clearCache()
    }

    public enum KeychainError: Error {
        case saveFailed
        case loadFailed
    }

}
