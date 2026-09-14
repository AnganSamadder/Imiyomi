import Foundation
import WaniKaniCore

#if DEBUG
protocol UITestAPITokenValidationAttemptStoring: Sendable {
    func consumeFirstAttempt() async throws -> Bool
}

struct UITestAPITokenValidator: APITokenValidating {
    enum Behavior: Equatable, Sendable {
        case accept
        case unauthorized
        case suspended
        case offlineOnce
        case serverErrorOnce(statusCode: Int)
        case rateLimitedOnce(retryAfter: Int)
    }

    let behavior: Behavior
    let automaticallyReleasesSuspension: Bool
    private let attemptState: any UITestAPITokenValidationAttemptStoring

    init(
        behavior: Behavior = .accept,
        automaticallyReleasesSuspension: Bool = false,
        attemptState: any UITestAPITokenValidationAttemptStoring =
            InMemoryUITestAPITokenValidationAttemptStore()
    ) {
        self.behavior = behavior
        self.automaticallyReleasesSuspension = automaticallyReleasesSuspension
        self.attemptState = attemptState
    }

    func validate(apiToken: String) async throws {
        switch behavior {
        case .accept where apiToken == "invalid-token", .unauthorized:
            throw NetworkError.unauthorized
        case .suspended:
            try await Task.sleep(
                nanoseconds: automaticallyReleasesSuspension ? 2_000_000_000 : UInt64.max
            )
        case .offlineOnce:
            if try await attemptState.consumeFirstAttempt() {
                throw NetworkError.noConnection
            }
            try validateAcceptedFixtureToken(apiToken)
        case .serverErrorOnce(let statusCode):
            if try await attemptState.consumeFirstAttempt() {
                throw NetworkError.serverError(statusCode: statusCode)
            }
            try validateAcceptedFixtureToken(apiToken)
        case .rateLimitedOnce(let retryAfter):
            if try await attemptState.consumeFirstAttempt() {
                throw NetworkError.rateLimited(retryAfter: retryAfter)
            }
            try validateAcceptedFixtureToken(apiToken)
        case .accept:
            return
        }
    }

    private func validateAcceptedFixtureToken(_ apiToken: String) throws {
        if apiToken == "invalid-token" {
            throw NetworkError.unauthorized
        }
    }
}

actor InMemoryUITestAPITokenValidationAttemptStore:
    UITestAPITokenValidationAttemptStoring
{
    private var didConsumeFirstAttempt = false

    func consumeFirstAttempt() async throws -> Bool {
        guard !didConsumeFirstAttempt else { return false }
        didConsumeFirstAttempt = true
        return true
    }
}
#endif
