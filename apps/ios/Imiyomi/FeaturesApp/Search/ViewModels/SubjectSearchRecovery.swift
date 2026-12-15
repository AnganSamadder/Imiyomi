import Foundation
import WaniKaniCore

protocol SubjectSearchRetryDelaying: Sendable {
    func wait(seconds: Int) async throws
}

struct SystemSubjectSearchRetryDelay: SubjectSearchRetryDelaying {
    func wait(seconds: Int) async throws {
        try await Task.sleep(for: .seconds(max(0, seconds)))
    }
}

protocol SubjectSearchDateProviding: Sendable {
    func currentDate() -> Date
}

struct SystemSubjectSearchDateProvider: SubjectSearchDateProviding {
    func currentDate() -> Date {
        Date()
    }
}

enum SubjectSearchFailure: Codable, Equatable, Sendable {
    case offline
    case serverError(statusCode: Int)
    case rateLimited(retryAfter: Int)
    case unavailable(message: String)

    init(error: Error) {
        if error is SubjectSearchFilterError {
            self = .unavailable(message: "These filters need a complete catalog. "
                + "Clear filters or reconnect and search again.")
            return
        }
        guard let networkError = error as? NetworkError else {
            self = .unavailable(message: error.localizedDescription)
            return
        }

        switch networkError {
        case .noConnection:
            self = .offline
        case .serverError(let statusCode):
            self = .serverError(statusCode: statusCode)
        case .rateLimited(let retryAfter):
            self = .rateLimited(retryAfter: max(0, retryAfter))
        default:
            self = .unavailable(message: error.localizedDescription)
        }
    }

    var title: String {
        switch self {
        case .offline:
            "You’re offline"
        case .serverError:
            "Search is temporarily unavailable"
        case .rateLimited:
            "Search is rate limited"
        case .unavailable:
            "Search unavailable"
        }
    }

    var message: String {
        switch self {
        case .offline:
            "Reconnect and retry. Your query is still here."
        case .serverError(let statusCode):
            "The server returned error \(statusCode). Your query is still here."
        case .rateLimited(let retryAfter) where retryAfter > 0:
            "Try again in \(retryAfter) \(retryAfter == 1 ? "second" : "seconds"). Your query is still here."
        case .rateLimited:
            "You can try your search again now."
        case .unavailable(let message):
            message
        }
    }

    var systemImage: String {
        switch self {
        case .offline:
            "wifi.slash"
        case .serverError:
            "server.rack"
        case .rateLimited:
            "clock.badge.exclamationmark"
        case .unavailable:
            "exclamationmark.triangle.fill"
        }
    }

    var accessibilityIdentifier: String {
        switch self {
        case .offline:
            "subject-search-failure-offline"
        case .serverError:
            "subject-search-failure-server"
        case .rateLimited:
            "subject-search-failure-rate-limited"
        case .unavailable:
            "subject-search-failure-unavailable"
        }
    }
}

struct SubjectSearchRecoverySnapshot: Codable, Equatable, Sendable {
    static let currentVersion = 2

    static func supportsVersion(_ version: Int) -> Bool { version == 1 || version == currentVersion }

    enum CompletedState: String, Codable, Equatable, Sendable {
        case loaded
        case empty
    }

    let version: Int
    let query: String
    let submittedQuery: String
    let failure: SubjectSearchFailure?
    let retryAt: Date?
    let completedState: CompletedState?
    let draftPreservesSubmittedOwner: Bool?
    let filter: SubjectSearchFilter?
    let submittedFilter: SubjectSearchFilter?

    init(
        version: Int = SubjectSearchRecoverySnapshot.currentVersion,
        query: String,
        submittedQuery: String,
        failure: SubjectSearchFailure?,
        retryAt: Date?,
        completedState: CompletedState? = nil,
        draftPreservesSubmittedOwner: Bool? = nil,
        filter: SubjectSearchFilter? = nil,
        submittedFilter: SubjectSearchFilter? = nil
    ) {
        self.version = version
        self.query = query
        self.submittedQuery = submittedQuery
        self.failure = failure
        self.retryAt = retryAt
        self.completedState = completedState
        self.draftPreservesSubmittedOwner = draftPreservesSubmittedOwner
        self.filter = filter
        self.submittedFilter = submittedFilter
    }
}
