import Foundation

public protocol APITokenValidating {
    func validate(apiToken: String) async throws
}

public struct WaniKaniAPITokenValidator: APITokenValidating {
    private let networkClient: NetworkClient

    public init(networkClient: NetworkClient? = nil) {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.apiTokenValidator)
        self.networkClient = networkClient ?? URLSessionNetworkClient()
    }

    public func validate(apiToken: String) async throws {
        let api = WaniKaniAPI(networkClient: networkClient, apiToken: apiToken)
        _ = try await api.getUser()
    }
}
