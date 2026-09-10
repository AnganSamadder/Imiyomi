import Foundation

public enum TodayCountsFailure: Equatable, Sendable {
    case offline, unauthorized, rateLimited, server, unreadable, blocked, unknown

    public init(error: Error) {
        guard let error = error as? NetworkError else { self = .unknown; return }
        switch error {
        case .noConnection: self = .offline
        case .unauthorized: self = .unauthorized
        case .rateLimited: self = .rateLimited
        case .serverError: self = .server
        case .decodingFailed: self = .unreadable
        case .requestBlockedByPolicy: self = .blocked
        case .invalidURL, .unknown: self = .unknown
        }
    }

    public var message: String {
        switch self {
        case .offline: "Couldn’t update counts. Reconnect and try again."
        case .unauthorized: "WaniKani rejected this credential. Check your account connection."
        case .rateLimited: "WaniKani is limiting requests. Retry when the wait has ended."
        case .server: "WaniKani couldn’t return your counts. Try again in a moment."
        case .unreadable: "WaniKani returned counts this app couldn’t read. Try again."
        case .blocked: "This app blocked the counts request. No credential was sent."
        case .unknown: "Couldn’t update counts. Please try again."
        }
    }
}
