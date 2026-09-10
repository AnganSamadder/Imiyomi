import XCTest
@testable import WaniKaniCore

// Run in the existing OS network-deny child lane without fixture selectors.
final class OfficialUsageLoaderTests: XCTestCase {
    private var session: URLSession!
    override func setUp() {
        super.setUp()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [OfficialUsageDenyProtocol.self]
        session = URLSession(configuration: configuration)
    }
    override func tearDown() {
        session.invalidateAndCancel()
        session = nil
        OfficialUsageDenyProtocol.requestHandler = nil
        super.tearDown()
    }

    func test_policyEnforcedLoader_denyAllPolicy_rejectsBeforeRawURLSessionLoading() async throws {
        var requestCount = 0
        OfficialUsageDenyProtocol.requestHandler = { request in
            requestCount += 1
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: nil
            )!
            return (response, Data())
        }
        let loader = PolicyEnforcedURLLoader(session: session, requestPolicy: .denyAll)

        do {
            _ = try await loader.loadData(for: URLRequest(url: URL(string: "https://example.invalid/raw")!))
            XCTFail("Raw URLSession loading must be rejected before its URLProtocol begins.")
        } catch let error as NetworkError {
            XCTAssertEqual(error, .requestBlockedByPolicy)
        } catch {
            XCTFail("Expected requestBlockedByPolicy, got \(error)")
        }

        XCTAssertEqual(requestCount, 0)
    }

    func test_policyEnforcedByteLoader_denyAllPolicy_rejectsBeforeRawURLSessionLoading() async throws {
        var requestCount = 0
        OfficialUsageDenyProtocol.requestHandler = { request in
            requestCount += 1
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: nil
            )!
            return (response, Data())
        }
        let loader = PolicyEnforcedURLLoader(session: session, requestPolicy: .denyAll)

        do {
            _ = try await loader.loadBytes(for: URLRequest(url: URL(string: "https://example.invalid/raw")!))
            XCTFail("Raw streaming must be rejected before its URLProtocol begins.")
        } catch let error as NetworkError {
            XCTAssertEqual(error, .requestBlockedByPolicy)
        } catch {
            XCTFail("Expected requestBlockedByPolicy, got \(error)")
        }

        XCTAssertEqual(requestCount, 0)
    }
}

private final class OfficialUsageDenyProtocol: URLProtocol {
    static var requestHandler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

    override class func canInit(with request: URLRequest) -> Bool {
        return true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        return request
    }

    override func startLoading() {
        guard let handler = OfficialUsageDenyProtocol.requestHandler else {
            XCTFail("No request handler set")
            return
        }

        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

