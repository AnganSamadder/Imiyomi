import Foundation
import WaniKaniCore

// MARK: - MockNetworkClient
public final class MockNetworkClient: NetworkClient, @unchecked Sendable {
    public var responses: [Any] = []
    public var capturedEndpoints: [Endpoint] = []
    private var callIndex = 0

    public init() {}

    public func request<T: Decodable>(_ endpoint: Endpoint) async throws -> T {
        capturedEndpoints.append(endpoint)

        guard callIndex < responses.count else {
            throw NSError(domain: "MockNetworkClient", code: -1, userInfo: [NSLocalizedDescriptionKey: "No more responses configured"])
        }

        let response = responses[callIndex]
        callIndex += 1

        if let error = response as? Error {
            throw error
        }

        guard let typedResponse = response as? T else {
            throw NSError(domain: "MockNetworkClient", code: -1, userInfo: [NSLocalizedDescriptionKey: "Type mismatch. Expected \(T.self), got \(type(of: response))"])
        }

        return typedResponse
    }
}
