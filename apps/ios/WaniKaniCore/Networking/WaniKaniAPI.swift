import Foundation

public final class WaniKaniAPI {
    private let networkClient: NetworkClient
    private let apiToken: String

    public init(networkClient: NetworkClient, apiToken: String) {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.waniKaniAPI)
        self.networkClient = networkClient
        self.apiToken = apiToken
    }

    // MARK: - Private Helpers

    private func buildHeaders() -> [String: String] {
        [
            "Authorization": "Bearer \(apiToken)",
            "Wanikani-Revision": "20170710"
        ]
    }

    private func endpoint(path: String, queryParameters: [String: String] = [:]) -> Endpoint {
        Endpoint(
            path: path,
            method: .get,
            headers: buildHeaders(),
            queryParameters: queryParameters
        )
    }

    public func getUser() async throws -> User {
        let envelope: ResourceEnvelope<User> = try await networkClient.request(
            endpoint(path: "/user")
        )
        return envelope.data
    }
}
