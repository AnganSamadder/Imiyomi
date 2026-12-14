import Foundation

/// Closed, transport-free Lesson queue read journeys used by fixture adapters.
public enum HermeticFixtureLessonQueueReadScript:
    String, Codable, CaseIterable, Hashable, Sendable
{
    case heldSuccess
    case heldOfflineOnce
    case heldServer503Once
    case heldRateLimitedPositiveOnce
    case heldRateLimitedZeroOnce
    case heldRateLimitedNegativeOnce
    case heldRateLimitedOversizedOnce
    case offlineOnce
    case offlineTwice
    case server503Once
    case rateLimitedPositiveOnce
    case rateLimitedZeroOnce
    case rateLimitedNegativeOnce
    case rateLimitedOversizedOnce

    var gate: HermeticFixtureReadGate {
        switch self {
        case .heldSuccess, .heldOfflineOnce, .heldServer503Once,
             .heldRateLimitedPositiveOnce, .heldRateLimitedZeroOnce,
             .heldRateLimitedNegativeOnce, .heldRateLimitedOversizedOnce:
            .heldUntilReleased
        case .offlineOnce, .offlineTwice, .server503Once, .rateLimitedPositiveOnce,
             .rateLimitedZeroOnce, .rateLimitedNegativeOnce, .rateLimitedOversizedOnce:
            .immediate
        }
    }

    var failureCount: Int {
        self == .offlineTwice ? 2 : (self == .heldSuccess ? 0 : 1)
    }

    var failureTerminal: HermeticFixtureLessonQueueReadTerminal? {
        switch self {
        case .heldSuccess:
            nil
        case .heldOfflineOnce, .offlineOnce, .offlineTwice:
            .offline
        case .heldServer503Once, .server503Once:
            .serverUnavailable(statusCode: 503)
        case .heldRateLimitedPositiveOnce, .rateLimitedPositiveOnce:
            .rateLimited(retryAfterSeconds: 3)
        case .heldRateLimitedZeroOnce, .rateLimitedZeroOnce:
            .rateLimited(retryAfterSeconds: 0)
        case .heldRateLimitedNegativeOnce, .rateLimitedNegativeOnce:
            .rateLimited(retryAfterSeconds: -1)
        case .heldRateLimitedOversizedOnce, .rateLimitedOversizedOnce:
            .rateLimited(retryAfterSeconds: Int.max)
        }
    }
}

/// Exact local terminal. Malformed rate-limit metadata remains visible to the adapter.
public enum HermeticFixtureLessonQueueReadTerminal: Equatable, Sendable {
    case succeeded
    case offline
    case serverUnavailable(statusCode: Int)
    case rateLimited(retryAfterSeconds: Int)
}

/// One durable Lesson queue read attempt without a repository or transport.
public struct HermeticFixtureLessonQueueReadExecutionResult: Equatable, Sendable {
    public let attempt: Int
    public let terminal: HermeticFixtureLessonQueueReadTerminal

    public init(attempt: Int, terminal: HermeticFixtureLessonQueueReadTerminal) {
        self.attempt = attempt
        self.terminal = terminal
    }
}
