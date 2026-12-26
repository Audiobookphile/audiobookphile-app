#if !SKIP
import Foundation
import Testing
@testable import Audiobookphile

/// Deterministic URLProtocol stub for exercising the API actor without a network.
private class StubURLProtocol: URLProtocol, @unchecked Sendable {
    struct RecordedRequest: Sendable {
        let url: URL?
        let method: String?
        let authorization: String?
    }

    typealias Handler = @Sendable (URLRequest) throws -> (statusCode: Int, body: Data)

    private static let lock = NSLock()
    nonisolated(unsafe) private static var handler: Handler?
    nonisolated(unsafe) private static var requests: [RecordedRequest] = []

    static func install(_ handler: @escaping Handler) {
        lock.lock()
        self.handler = handler
        requests = []
        lock.unlock()
    }

    static func recordedRequests() -> [RecordedRequest] {
        lock.lock()
        defer { lock.unlock() }
        return requests
    }

    static func reset() {
        lock.lock()
        handler = nil
        requests = []
        lock.unlock()
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.lock.lock()
        let currentHandler = Self.handler
        Self.requests.append(
            RecordedRequest(
                url: request.url,
                method: request.httpMethod,
                authorization: request.value(forHTTPHeaderField: "Authorization")
            )
        )
        Self.lock.unlock()

        guard let handler = currentHandler else {
            client?.urlProtocol(self, didFailWithError: URLError(.unknown))
            return
        }

        do {
            let result = try handler(request)
            guard let url = request.url,
                  let response = HTTPURLResponse(
                      url: url,
                      statusCode: result.statusCode,
                      httpVersion: "HTTP/1.1",
                      headerFields: ["Content-Type": "application/json"]
                  ) else {
                client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
                return
            }
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: result.body)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

private func makeAPI(handler: @escaping StubURLProtocol.Handler) -> AudiobookphileAPI {
    StubURLProtocol.install(handler)
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [StubURLProtocol.self]
    config.urlCache = nil
    config.requestCachePolicy = .reloadIgnoringLocalCacheData
    return AudiobookphileAPI(session: URLSession(configuration: config), sendsRemoteLogout: false)
}

@Suite("API request hardening", .serialized)
struct APIRequestHardeningTests {

    @Test func cancelledRequestIsNeitherRetriedNorWrappedAsNetworkError() async {
        defer { StubURLProtocol.reset() }
        let api = makeAPI { _ in throw URLError(.cancelled) }
        await api.configure(serverURL: "https://api.example.test", token: "token", refreshToken: "refresh")

        do {
            _ = try await api.getLibraries()
            Issue.record("Expected CancellationError")
        } catch is CancellationError {
            // Expected: cancellation is the caller's intent, not a network failure.
        } catch {
            Issue.record("Unexpected error: \(error)")
        }

        #expect(StubURLProtocol.recordedRequests().count == 1)
    }

    @Test func unauthorizedWithoutRefreshTokenClearsSessionAndExpires() async {
        defer { StubURLProtocol.reset() }
        let api = makeAPI { _ in (401, Data("{\"error\":{\"message\":\"Unauthorized\"}}".utf8)) }
        await api.configure(serverURL: "https://api.example.test", token: "expired", refreshToken: "")

        do {
            _ = try await api.getLibraries()
            Issue.record("Expected sessionExpired")
        } catch APIError.sessionExpired {
            // Expected: no refresh token means the session cannot recover.
        } catch {
            Issue.record("Unexpected error: \(error)")
        }

        let isAuthenticated = await api.isAuthenticated
        let accessToken = await api.accessToken
        #expect(!isAuthenticated)
        #expect(accessToken.isEmpty)
        #expect(StubURLProtocol.recordedRequests().count == 1)
    }

    @Test func playbackSessionResponseDoesNotWriteDebugDumps() async throws {
        defer { StubURLProtocol.reset() }
        let sessionJSON = """
        {"id":"session-1","userId":"user-1","libraryId":"lib-1","libraryItemId":"item-1",\
        "displayTitle":"Title","displayAuthor":"Author","duration":120,"playMethod":0,\
        "mediaPlayer":"SKIP-ExoPlayer","mediaType":"book","audioTracks":[],"chapters":[],\
        "currentTime":12.5,"playbackRate":1.0,"startedAt":0,"updatedAt":0}
        """
        let api = makeAPI { _ in (200, Data(sessionJSON.utf8)) }
        await api.configure(serverURL: "https://api.example.test", token: "token", refreshToken: "refresh")

        let tempDir = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        let rawDump = tempDir.appendingPathComponent("playback_session_raw.json")
        let decodeDump = tempDir.appendingPathComponent("playback_session_decode_error.txt")
        try? FileManager.default.removeItem(at: rawDump)
        try? FileManager.default.removeItem(at: decodeDump)

        let session = try await api.startPlaybackSession(libraryItemId: "item-1")

        #expect(session.id == "session-1")
        #expect(!FileManager.default.fileExists(atPath: rawDump.path))
        #expect(!FileManager.default.fileExists(atPath: decodeDump.path))
        let requests = StubURLProtocol.recordedRequests()
        #expect(requests.count == 1)
        #expect(requests.first?.authorization == "Bearer token")
    }
}
#endif
