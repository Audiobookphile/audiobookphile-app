//
//  WebAuthnCodecTests.swift
//  AudiobookphileTests
//

import Testing
import Foundation
@testable import Audiobookphile

/// The base64url codec the WebAuthn flow shares with the API envelope.
/// Vectors follow RFC 4648 §5 semantics (URL-safe alphabet, optional pad).
@Suite struct WebAuthnCodecTests {

    @Test func rfc4648Vectors() {
        #expect(WebAuthnCodec.base64urlEncode(Data([0xFB, 0xFF])) == "-_8")
        #expect(WebAuthnCodec.base64urlEncode(Data([0xFB, 0xFF, 0xBF])) == "-_-_")
        #expect(WebAuthnCodec.base64urlDecode("-_8") == Data([0xFB, 0xFF]))
        #expect(WebAuthnCodec.base64urlDecode("-_-_") == Data([0xFB, 0xFF, 0xBF]))
    }

    @Test func helloWorldVectorAndPaddingTolerance() throws {
        let data = Data("Hello, World!".utf8)
        #expect(WebAuthnCodec.base64urlEncode(data) == "SGVsbG8sIFdvcmxkIQ")
        // Accepts both padded and unpadded decodings of the same payload.
        #expect(WebAuthnCodec.base64urlDecode("SGVsbG8sIFdvcmxkIQ") == data)
        #expect(WebAuthnCodec.base64urlDecode("SGVsbG8sIFdvcmxkIQ==") == data)
    }

    @Test func roundTripAcrossByteLengths() {
        // Sizes 1...70 walk every base64 padding residue (︉⋯≡0,1,2,3 mod 3).
        let payload = Data((0..<70).map { UInt8(($0 * 37 + 11) % 256) })
        for size in 1...70 {
            let slice = payload.prefix(size)
            let encoded = WebAuthnCodec.base64urlEncode(slice)
            #expect(!encoded.contains("+"))
            #expect(!encoded.contains("/"))
            #expect(!encoded.contains("="))
            #expect(WebAuthnCodec.base64urlDecode(encoded) == slice)
        }
    }

    @Test func emptyRoundTrip() {
        #expect(WebAuthnCodec.base64urlEncode(Data()) == "")
        #expect(WebAuthnCodec.base64urlDecode("") == Data())
    }

    @Test func invalidInputFailsClosed() {
        #expect(WebAuthnCodec.base64urlDecode("!!!") == nil)
        #expect(WebAuthnCodec.base64urlDecode("abc$") == nil)
        #expect(WebAuthnCodec.base64urlDecode("SG VsbG8") == nil)
        #expect(WebAuthnCodec.base64urlDecode("🙂") == nil)
    }

    @Test func standardBase64StillDecodes() {
        // Legacy payloads created before the URL-safe migration remain valid.
        #expect(WebAuthnCodec.base64urlDecode("SGVsbG8=") == Data("Hello".utf8))
    }
}
