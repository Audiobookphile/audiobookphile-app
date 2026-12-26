//
//  CoverCacheKeyTests.swift
//  AudiobookphileTests
//

import XCTest
@testable import Audiobookphile

@MainActor
final class CoverCacheKeyTests: XCTestCase {

    func testCoverCacheKeyIgnoresRotatingAuthParams() throws {
        let first = URL(string: "https://example.supabase.co/cover/item?id=42&width=400&token=abc&apikey=one&ts=7")!
        let second = URL(string: "https://example.supabase.co/cover/item?id=42&width=400&token=zzz&apikey=two&ts=7")!
        let otherItem = URL(string: "https://example.supabase.co/cover/item?id=43&width=400&token=abc&ts=7")!

        XCTAssertEqual(canonicalCoverURLString(first), canonicalCoverURLString(second))
        XCTAssertNotEqual(canonicalCoverURLString(first), canonicalCoverURLString(otherItem))
        XCTAssertFalse(canonicalCoverURLString(first).contains("token="))
    }

}
