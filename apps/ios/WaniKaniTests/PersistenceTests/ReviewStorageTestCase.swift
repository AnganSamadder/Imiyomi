import XCTest

@MainActor
class ReviewStorageTestCase: XCTestCase {
    override func setUp() {
        super.setUp()
        XCTAssertTrue(URLProtocol.registerClass(ReviewStorageNetworkDeny.self))
    }

    override func tearDown() {
        URLProtocol.unregisterClass(ReviewStorageNetworkDeny.self)
        super.tearDown()
    }
}

private final class ReviewStorageNetworkDeny: URLProtocol {
    override static func canInit(with request: URLRequest) -> Bool { true }
    override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        XCTFail("Review storage tests must not send network requests")
        client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
    }
    override func stopLoading() {}
}
