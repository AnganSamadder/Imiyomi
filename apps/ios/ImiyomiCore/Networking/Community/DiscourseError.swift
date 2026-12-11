import Foundation

public enum DiscourseError: Error, Equatable, LocalizedError, Sendable {
    case invalidURL
    case invalidResponse
    case unauthorized
    case permissionDenied
    case rateLimited(retryAfter: Int)
    case server(statusCode: Int)
    case decodeFailure
    case transport
    /// A local policy or request-construction boundary proved that no write left the device.
    case requestNotSent
    /// The request may have been accepted, but its response was not received.
    case responseLost
    /// An authoritative client response proved that the write was rejected before acceptance.
    case notAccepted(statusCode: Int)
    case invalidSearchQuery
    case unsupportedSearchScope(CommunitySearchScope)
    case unsupportedWriteAction(String)

    public var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Invalid community URL."
        case .invalidResponse:
            return "Invalid response from community service."
        case .unauthorized:
            return "Community session is unauthorized."
        case .permissionDenied:
            return "Community action was denied."
        case .rateLimited(let retryAfter):
            return "Community rate limit reached. Retry in \(retryAfter) seconds."
        case .server(let statusCode):
            return "Community server error (\(statusCode))."
        case .decodeFailure:
            return "Unable to decode community response."
        case .transport:
            return "Community request failed due to connectivity issues."
        case .requestNotSent:
            return "Community request was not sent."
        case .responseLost:
            return "Community may have accepted the request, but its response was lost."
        case .notAccepted(let statusCode):
            return "Community rejected the request (status \(statusCode))."
        case .invalidSearchQuery:
            return "Enter a Community search query."
        case .unsupportedSearchScope(let scope):
            return "Community search does not support the \(scope.displayName) scope."
        case .unsupportedWriteAction(let action):
            return "Community action is not supported: \(action)."
        }
    }
}
