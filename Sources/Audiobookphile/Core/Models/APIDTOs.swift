//
//  APIDTOs.swift
//  Audiobookphile
//
//  API response DTOs extracted verbatim from AudiobookphileAPI.swift.
//  All types are top-level (public); they were already top-level there, so
//  references stay bare (e.g. `LoginResponse`, `SearchResponse`). No name
//  collisions with other top-level types in Sources/.
//

import Foundation
// MARK: - Response Models

public struct TwoFactorMethodsMap: Codable, Sendable {
    public let totp: Bool?
    public let pin: Bool?
    public let biometric: Bool?
}

public struct LoginResponse: Codable, Sendable {
    public let user: User?
    public let requires2FA: Bool?
    public let userId: String?
    public let email: String?
    public let tempToken: String?
    public let methods: TwoFactorMethodsMap?
}

public struct TwoFactorEnrollResponse: Codable, Sendable {
    public let secret: String?
    public let uri: String?
    public let error: String?
}

public struct TwoFactorActionResponse: Codable, Sendable {
    public let success: Bool?
    public let error: String?
}

public struct TwoFactorStatusResponse: Codable, Sendable {
    public let enabled: Bool
    public let totpEnrolled: Bool?
    public let pinEnrolled: Bool?
    public let biometricEnrolled: Bool?
    public let passkeys: [TwoFactorPasskeyInfo]?
    public let methods: [String]?
}

public struct TwoFactorPasskeyInfo: Codable, Sendable {
    public let id: String
    public let credentialId: String?
    public let deviceName: String?
    public let createdAt: String?
    public let lastUsedAt: String?
}

// MARK: - WebAuthn (passkeys)

public struct WebAuthnAllowedCredential: Codable, Sendable {
    public let type: String?
    public let id: String
    public let transports: [String]?

    public init(type: String? = nil, id: String, transports: [String]? = nil) {
        self.type = type
        self.id = id
        self.transports = transports
    }
}

public struct WebAuthnLoginOptionsResponse: Codable, Sendable {
    public let challenge: String
    public let rpId: String
    public let origin: String?
    public let timeout: Int?
    public let allowCredentials: [WebAuthnAllowedCredential]?
    public let userVerification: String?
}

public struct WebAuthnRp: Codable, Sendable {
    public let name: String
    public let id: String
}

public struct WebAuthnUser: Codable, Sendable {
    public let id: String
    public let name: String
    public let displayName: String
}

public struct WebAuthnAuthenticatorSelection: Codable, Sendable {
    public let residentKey: String?
    public let userVerification: String?
}

public struct WebAuthnRegisterOptionsResponse: Codable, Sendable {
    public let rp: WebAuthnRp?
    public let user: WebAuthnUser?
    public let challenge: String
    public let excludeCredentials: [WebAuthnAllowedCredential]?
    public let authenticatorSelection: WebAuthnAuthenticatorSelection?
    public let attestation: String?
}

public struct WebAuthnActionResponse: Codable, Sendable {
    public let success: Bool?
    public let enrolled: String?
    public let credentialId: String?
    public let error: String?
}

/// Placeholder response for endpoints that return JSON but we don't need to decode.
public struct EmptyResponse: Codable, Sendable {}

public struct InviteUserResponse: Codable, Sendable {
    public let success: Bool?
    public let error: String?
}

public struct BulkSyncResponse: Codable, Sendable {
    public let success: Bool?
    public let syncedSessionIds: [String]?
    public let error: String?
}

public struct LibrariesResponse: Codable, Sendable {
    public let libraries: [Library]
}

public struct LibraryItemsResponse: Codable, Sendable {
    public let results: [Book]
    public let total: Int
    public let limit: Int
    public let page: Int

    enum CodingKeys: String, CodingKey {
        case results, total, limit, page
    }

    public init(results: [Book], total: Int, limit: Int, page: Int) {
        self.results = results
        self.total = total
        self.limit = limit
        self.page = page
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        results = (try container.decodeIfPresent([Book].self, forKey: .results)) ?? []
        total = (try container.decodeIfPresent(Int.self, forKey: .total)) ?? results.count
        limit = (try container.decodeIfPresent(Int.self, forKey: .limit)) ?? 0
        page = (try container.decodeIfPresent(Int.self, forKey: .page)) ?? 0
    }
}

public struct SearchResponse: Codable, Sendable {
    public struct SearchResult: Codable, Sendable {
        public let libraryItem: Book
        public let matchKey: String?
        public let matchText: String?
    }
    public let results: [SearchResult]
}

public struct PersonalizedShelf: Codable, Sendable {
    public let id: String
    public let label: String
    public let labelStringKey: String
    public let type: String
    public let entities: [Book]
    public let total: Int
}

public struct AuthorsResponse: Codable, Sendable {
    public let authors: [AuthorSummary]
    public let total: Int
    public let limit: Int
    public let page: Int
}

public struct SeriesResponse: Codable, Sendable {
    public let results: [SeriesSummary]
    public let total: Int
    public let limit: Int
    public let page: Int
}

public struct CollectionsResponse: Codable, Sendable {
    public let results: [CollectionSummary]
    public let total: Int
    public let limit: Int
    public let page: Int
}

public struct PlaylistsResponse: Codable, Sendable {
    public let results: [PlaylistSummary]
    public let total: Int
    public let limit: Int
    public let page: Int
}
