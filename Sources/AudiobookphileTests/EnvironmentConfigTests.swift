import XCTest
@testable import Audiobookphile

final class EnvironmentConfigTests: XCTestCase {

    func testServerURLResolution() {
        let server = EnvironmentConfig.serverURL
        XCTAssertFalse(server.isEmpty)
        XCTAssertFalse(server.hasSuffix("/api"))
        XCTAssertTrue(server.starts(with: "http"))
    }

    func testServerURLNormalization() {
        XCTAssertEqual(EnvironmentConfig.normalizedServerURL(""), "https://audiobookphile.app")
        XCTAssertEqual(
            EnvironmentConfig.normalizedServerURL("https://audiobookphile.app/api"),
            "https://audiobookphile.app"
        )
        XCTAssertEqual(
            EnvironmentConfig.normalizedServerURL("https://example.test/prefix"),
            "https://example.test/prefix"
        )
    }

    func testSupabaseURLValidation() {
        XCTAssertEqual(
            EnvironmentConfig.validatedSupabaseURL("https://example.supabase.co"),
            "https://example.supabase.co"
        )
        XCTAssertEqual(
            EnvironmentConfig.validatedSupabaseURL("  https://example.supabase.co\n"),
            "https://example.supabase.co"
        )
        // Fail closed: empty, truncated ("https:"), and placeholder values are rejected.
        XCTAssertEqual(EnvironmentConfig.validatedSupabaseURL(""), "")
        XCTAssertEqual(EnvironmentConfig.validatedSupabaseURL("https:"), "")
        XCTAssertEqual(EnvironmentConfig.validatedSupabaseURL("https://test.supabase.co"), "")
        XCTAssertEqual(EnvironmentConfig.validatedSupabaseURL("https://your-supabase-url.supabase.co"), "")

        let configured = EnvironmentConfig.supabaseURL
        if !configured.isEmpty {
            XCTAssertTrue(configured.hasPrefix("https://"))
            XCTAssertFalse(configured.contains("test.supabase.co"))
        }
    }

    func testSupabaseAnonKeyValidation() {
        let key = "synthetic-anon-key-for-tests"
        XCTAssertEqual(EnvironmentConfig.validatedSupabaseAnonKey(key), key)
        XCTAssertEqual(EnvironmentConfig.validatedSupabaseAnonKey("  \(key)\n"), key)
        XCTAssertEqual(EnvironmentConfig.validatedSupabaseAnonKey(""), "")
        XCTAssertEqual(EnvironmentConfig.validatedSupabaseAnonKey("testkey"), "")
        XCTAssertEqual(EnvironmentConfig.validatedSupabaseAnonKey("your_supabase_anon_key"), "")

        let configured = EnvironmentConfig.supabaseAnonKey
        if !configured.isEmpty {
            XCTAssertNotEqual(configured, "testkey")
        }
    }
}
