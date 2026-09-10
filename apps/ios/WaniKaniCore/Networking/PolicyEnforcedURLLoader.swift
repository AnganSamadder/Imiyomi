import Foundation

/// Applies the active request policy before delegating raw URL loading to a session.
public struct PolicyEnforcedURLLoader: Sendable {
    private let session: URLSession
    private let requestPolicy: NetworkRequestPolicy

    /// Creates a loader backed by an injectable session and request policy.
    public init(
        session: URLSession? = nil,
        requestPolicy: NetworkRequestPolicy = .currentProcess
    ) {
        ProductionDependencyConstructionAudit.preconditionProductionMode(
            .policyEnforcedURLLoader
        )
        self.session = session ?? .shared
        self.requestPolicy = requestPolicy
    }

    /// Loads a complete response after validating the request.
    public func loadData(for request: URLRequest) async throws -> (Data, URLResponse) {
        try requestPolicy.validate(request)
        return try await session.data(for: request)
    }

    /// Opens a streaming response after validating the request.
    public func loadBytes(for request: URLRequest) async throws -> (URLSession.AsyncBytes, URLResponse) {
        try requestPolicy.validate(request)
        return try await session.bytes(for: request)
    }
}

