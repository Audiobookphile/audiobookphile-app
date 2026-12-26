//
//  APIError.swift
//  Audiobookphile
//
//  API error taxonomy, extracted verbatim from AudiobookphileAPI.swift.
//

import Foundation
// MARK: - API Errors

public enum APIError: LocalizedError {
    case invalidResponse
    case authenticationFailed
    case serverError(statusCode: Int, message: String, code: String?)
    case networkError(underlying: Error)
    case noRefreshToken
    case tokenRefreshFailed
    case sessionExpired
    case syncFailed

    public var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "Invalid response from server"
        case .authenticationFailed:
            return "Authentication failed. Check your credentials."
        case .serverError(let statusCode, let message, let code):
            if let code = code {
                return "\(message) (\(code))"
            }
            return "\(message) (status: \(statusCode))"
        case .networkError(let underlying):
            return "Network error: \(underlying.localizedDescription)"
        case .noRefreshToken:
            return "No refresh token available"
        case .tokenRefreshFailed:
            return "Failed to refresh authentication"
        case .sessionExpired:
            return "Your session has expired. Please login again."
        case .syncFailed:
            return "Failed to sync progress"
        }
    }
}
