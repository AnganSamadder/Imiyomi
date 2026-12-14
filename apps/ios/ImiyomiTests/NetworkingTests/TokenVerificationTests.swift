import Foundation
import Testing
@testable import WaniKaniCore

struct TokenVerificationTests {
    @Test func defaultSessionDisablesAmbientStorage() {
        let configuration = URLSessionNetworkClient.verificationSessionConfiguration()
        #expect(configuration.urlCache == nil)
        #expect(configuration.urlCredentialStorage == nil)
        #expect(configuration.httpCookieStorage == nil)
    }

    @Test func delegateRefusesAnOutboundRedirect() async throws {
        let session = session(using: ForbiddenLoadingProtocol.self)
        defer { session.invalidateAndCancel() }
        let original = try #require(URL(string: "https://api.wanikani.com/v2/user"))
        let redirected = URLRequest(url: try #require(URL(string: "https://unexpected.invalid/user")))
        let response = try #require(HTTPURLResponse(url: original, statusCode: 302,
                                                   httpVersion: nil, headerFields: nil))
        let task = session.dataTask(with: original)
        defer { task.cancel() }
        let result: URLRequest? = await withCheckedContinuation { continuation in
            VerificationRedirectDelegate().urlSession(
                session, task: task, willPerformHTTPRedirection: response, newRequest: redirected
            ) { request in
                continuation.resume(returning: request)
            }
        }
        #expect(result == nil)
    }

    @Test func rejectsAResponseFromAnotherEndpoint() async throws {
        let session = session(using: WrongResponseOriginProtocol.self)
        defer { session.invalidateAndCancel() }
        let validator = WaniKaniAPITokenValidator(networkClient: URLSessionNetworkClient(session: session))
        await #expect(throws: NetworkError.invalidURL) {
            try await validator.validate(apiToken: "synthetic-unit-token")
        }
    }

    @Test func readsUserUsingAuthenticatedGetAndDecodesDates() async throws {
        let session = session(using: VerifiedUserProtocol.self)
        defer { session.invalidateAndCancel() }
        let api = WaniKaniAPI(
            networkClient: URLSessionNetworkClient(session: session),
            apiToken: "synthetic-unit-token"
        )

        let user = try await api.getUser()

        #expect(user.id == "synthetic-account")
        #expect(user.level == 3)
        #expect(user.username == "Fixture")
        #expect(user.startedAt.timeIntervalSince1970 == 1704067200.125)
        #expect(user.subscription.periodEndsAt?.timeIntervalSince1970 == 1735689600)
        #expect(user.currentVacationStartedAt == nil)
    }

    @Test @MainActor func unknownSubscriptionKeepsTheUserAndOnlyFreeAccess() async throws {
        let session = session(using: UnknownSubscriptionProtocol.self)
        defer { session.invalidateAndCancel() }
        let api = WaniKaniAPI(
            networkClient: URLSessionNetworkClient(session: session),
            apiToken: "synthetic-unit-token"
        )

        let user = try await api.getUser()

        #expect(user.id == "synthetic-account")
        #expect(user.subscription == Subscription(active: false, type: .free, maxLevelGranted: 3))
        let store = PersistenceManager(inMemory: true)
        try store.saveUserOrThrow(user)
        #expect(store.fetchUser() == user)
        #expect(store.maximumSubjectLevel == 3)
    }

    @Test func validatorRequiresARealDecodedUserResponse() async throws {
        let session = session(using: VerifiedUserProtocol.self)
        defer { session.invalidateAndCancel() }
        let validator = WaniKaniAPITokenValidator(networkClient: URLSessionNetworkClient(session: session))
        try await validator.validate(apiToken: "synthetic-unit-token")
    }

    @Test(arguments: Failure.allCases)
    func propagatesVerificationFailure(_ failure: Failure) async throws {
        let session = session(using: failure.protocolClass)
        defer { session.invalidateAndCancel() }
        let validator = WaniKaniAPITokenValidator(networkClient: URLSessionNetworkClient(
            session: session,
            now: { Date(timeIntervalSince1970: 100.25) }
        ))

        await #expect(throws: failure.expectedError) {
            try await validator.validate(apiToken: "synthetic-unit-token")
        }
    }

    @Test func preservesCancellation() async throws {
        let session = session(using: CancelledProtocol.self)
        defer { session.invalidateAndCancel() }
        let validator = WaniKaniAPITokenValidator(networkClient: URLSessionNetworkClient(session: session))
        await #expect(throws: CancellationError.self) {
            try await validator.validate(apiToken: "synthetic-unit-token")
        }
    }

    @Test func explicitDenialPreventsURLLoading() async throws {
        let session = session(using: ForbiddenLoadingProtocol.self)
        defer { session.invalidateAndCancel() }
        let validator = WaniKaniAPITokenValidator(networkClient: URLSessionNetworkClient(
            session: session, requestPolicy: .denyAll
        ))
        await #expect(throws: NetworkError.requestBlockedByPolicy) {
            try await validator.validate(apiToken: "synthetic-unit-token")
        }
    }

    @Test func syntheticTransportRejectsUnexpectedHostsWithoutFallback() async throws {
        let session = session(using: VerifiedUserProtocol.self)
        defer { session.invalidateAndCancel() }
        let client = URLSessionNetworkClient(
            baseURL: try #require(URL(string: "https://unexpected.invalid/v2")), session: session
        )
        let validator = WaniKaniAPITokenValidator(networkClient: client)
        await #expect(throws: NetworkError.noConnection) {
            try await validator.validate(apiToken: "synthetic-unit-token")
        }
    }

    @Test(arguments: ["-UITesting", "-UITestAccount", "-FixtureAccount"])
    func fixtureArgumentsOverrideAnExplicitAllowPolicy(_ argument: String) throws {
        let request = URLRequest(url: try #require(URL(string: "https://api.wanikani.com/v2/user")))
        #expect(throws: NetworkError.requestBlockedByPolicy) {
            try NetworkRequestPolicy.allowAll.validate(request, arguments: [argument], environment: [:])
        }
        #expect(ProductionDependencyConstructionAudit.disposition(
            for: .apiTokenValidator, arguments: [argument], environment: [:]
        ) == .blocked)
    }

    @Test(arguments: ["WANIKANI_UI_TESTING", "WANIKANI_NETWORK_DENY_ALL"])
    func denialEnvironmentOverridesAnExplicitAllowPolicy(_ key: String) throws {
        let request = URLRequest(url: try #require(URL(string: "https://api.wanikani.com/v2/user")))
        #expect(throws: NetworkError.requestBlockedByPolicy) {
            try NetworkRequestPolicy.allowAll.validate(request, arguments: [], environment: [key: "1"])
        }
    }

    private func session(using protocolClass: URLProtocol.Type) -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [protocolClass]
        configuration.urlCache = nil
        configuration.urlCredentialStorage = nil
        configuration.httpCookieStorage = nil
        return URLSession(configuration: configuration)
    }

    enum Failure: CaseIterable {
        case unauthorized, server, malformedJSON, missingUserFields, offline
        case resetBoundary, retryAfter, defaultRateLimit
        case nanReset, infiniteReset, negativeInfiniteReset, hugeReset, negativeHugeReset
        case nonnumericReset, invalidResetWithoutRetry

        var protocolClass: URLProtocol.Type {
            switch self {
            case .unauthorized: UnauthorizedProtocol.self
            case .server: ServerErrorProtocol.self
            case .malformedJSON: MalformedJSONProtocol.self
            case .missingUserFields: MissingUserFieldsProtocol.self
            case .offline: OfflineProtocol.self
            case .resetBoundary: ResetBoundaryProtocol.self
            case .retryAfter: RetryAfterProtocol.self
            case .defaultRateLimit: DefaultRateLimitProtocol.self
            case .nanReset: NaNResetProtocol.self
            case .infiniteReset: InfiniteResetProtocol.self
            case .negativeInfiniteReset: NegativeInfiniteResetProtocol.self
            case .hugeReset: HugeResetProtocol.self
            case .negativeHugeReset: NegativeHugeResetProtocol.self
            case .nonnumericReset: NonnumericResetProtocol.self
            case .invalidResetWithoutRetry: InvalidResetWithoutRetryProtocol.self
            }
        }

        var expectedError: NetworkError {
            switch self {
            case .unauthorized: .unauthorized
            case .server: .serverError(statusCode: 503)
            case .malformedJSON, .missingUserFields: .decodingFailed(URLError(.cannotDecodeContentData))
            case .offline: .noConnection
            case .resetBoundary: .rateLimited(retryAfter: 5)
            case .retryAfter: .rateLimited(retryAfter: 7)
            case .defaultRateLimit: .rateLimited(retryAfter: 60)
            case .nanReset, .infiniteReset, .negativeInfiniteReset, .hugeReset, .negativeHugeReset,
                 .nonnumericReset: .rateLimited(retryAfter: 7)
            case .invalidResetWithoutRetry: .rateLimited(retryAfter: 60)
            }
        }
    }
}

// Every session installs one immutable protocol class. No global response handler,
// registry, live service, credential store, or shared mutable fixture state is used.
private class SyntheticUserProtocol: URLProtocol, @unchecked Sendable {
    class var statusCode: Int { 200 }
    class var responseHeaders: [String: String] { [:] }
    class var responseData: Data { Data() }
    class var transportFailure: URLError? { nil }
    class var responseURL: URL? { nil }

    // Returning true for every request prevents Foundation's real transport fallback.
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard request.url?.absoluteString == "https://api.wanikani.com/v2/user",
              request.httpMethod == "GET",
              request.httpBody == nil,
              request.cachePolicy == .reloadIgnoringLocalAndRemoteCacheData,
              request.httpShouldHandleCookies == false,
              request.value(forHTTPHeaderField: "Authorization") == "Bearer synthetic-unit-token",
              request.value(forHTTPHeaderField: "Wanikani-Revision") == "20170710" else {
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
            return
        }
        if let failure = Self.transportFailure {
            client?.urlProtocol(self, didFailWithError: failure)
            return
        }
        guard let url = Self.responseURL ?? request.url,
              let response = HTTPURLResponse(url: url, statusCode: Self.statusCode,
                                             httpVersion: nil, headerFields: Self.responseHeaders) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Self.responseData)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

private final class UnknownSubscriptionProtocol: SyntheticUserProtocol, @unchecked Sendable {
    override static var responseData: Data { VerifiedUserProtocol.profile(subscriptionType: "unknown") }
}

private final class VerifiedUserProtocol: SyntheticUserProtocol, @unchecked Sendable {
    override static var responseData: Data { profile(subscriptionType: "recurring") }

    static func profile(subscriptionType: String) -> Data {
        Data(#"""
        {"object":"user","url":"https://api.wanikani.com/v2/user","data_updated_at":null,
         "data":{"id":"synthetic-account","username":"Fixture","level":3,
         "profile_url":"https://www.wanikani.com/users/Fixture","started_at":"2024-01-01T00:00:00.125Z",
         "current_vacation_started_at":null,
         "subscription":{"active":true,"type":"\#(subscriptionType)","max_level_granted":60,
                         "period_ends_at":"2025-01-01T00:00:00Z"},
         "preferences":{"default_voice_actor_id":1,"lessons_autoplay_audio":false,"lessons_batch_size":5,
         "lessons_presentation_order":"ascending_level_then_subject","reviews_autoplay_audio":false,
         "reviews_display_srs_indicator":true,"extra_study_autoplay_audio":false,"reviews_presentation_order":"shuffled"}}}
        """#.utf8)
    }
}

private final class UnauthorizedProtocol: SyntheticUserProtocol, @unchecked Sendable {
    override class var statusCode: Int { 401 }
}
private final class ServerErrorProtocol: SyntheticUserProtocol, @unchecked Sendable {
    override class var statusCode: Int { 503 }
}
private final class MalformedJSONProtocol: SyntheticUserProtocol, @unchecked Sendable {
    override class var responseData: Data { Data("{".utf8) }
}
private final class MissingUserFieldsProtocol: SyntheticUserProtocol, @unchecked Sendable {
    override class var responseData: Data {
        Data(#"{"object":"user","url":"https://api.wanikani.com/v2/user","data":{}}"#.utf8)
    }
}
private final class OfflineProtocol: SyntheticUserProtocol, @unchecked Sendable {
    override class var transportFailure: URLError? { URLError(.notConnectedToInternet) }
}
private final class CancelledProtocol: SyntheticUserProtocol, @unchecked Sendable {
    override class var transportFailure: URLError? { URLError(.cancelled) }
}
private final class ResetBoundaryProtocol: SyntheticUserProtocol, @unchecked Sendable {
    override class var statusCode: Int { 429 }
    override class var responseHeaders: [String: String] { ["RateLimit-Reset": "105.01", "Retry-After": "1"] }
}
private final class RetryAfterProtocol: SyntheticUserProtocol, @unchecked Sendable {
    override class var statusCode: Int { 429 }
    override class var responseHeaders: [String: String] { ["Retry-After": "7"] }
}
private final class DefaultRateLimitProtocol: SyntheticUserProtocol, @unchecked Sendable {
    override class var statusCode: Int { 429 }
}
private final class ForbiddenLoadingProtocol: SyntheticUserProtocol, @unchecked Sendable {
    override func startLoading() {
        Issue.record("The deny-all client started URL loading.")
        client?.urlProtocol(self, didFailWithError: URLError(.resourceUnavailable))
    }
}

private final class WrongResponseOriginProtocol: SyntheticUserProtocol, @unchecked Sendable {
    override class var responseURL: URL? { URL(string: "https://unexpected.invalid/v2/user") }
}

private class InvalidResetProtocol: SyntheticUserProtocol, @unchecked Sendable {
    class var resetHeader: String { "NaN" }
    override class var statusCode: Int { 429 }
    override class var responseHeaders: [String: String] {
        ["RateLimit-Reset": resetHeader, "Retry-After": "7"]
    }
}
private final class NaNResetProtocol: InvalidResetProtocol, @unchecked Sendable {}
private final class InfiniteResetProtocol: InvalidResetProtocol, @unchecked Sendable {
    override class var resetHeader: String { "inf" }
}
private final class NegativeInfiniteResetProtocol: InvalidResetProtocol, @unchecked Sendable {
    override class var resetHeader: String { "-inf" }
}
private final class HugeResetProtocol: InvalidResetProtocol, @unchecked Sendable {
    override class var resetHeader: String { "1e100" }
}
private final class NegativeHugeResetProtocol: InvalidResetProtocol, @unchecked Sendable {
    override class var resetHeader: String { "-1e100" }
}
private final class NonnumericResetProtocol: InvalidResetProtocol, @unchecked Sendable {
    override class var resetHeader: String { "not-a-timestamp" }
}
private final class InvalidResetWithoutRetryProtocol: InvalidResetProtocol, @unchecked Sendable {
    override class var responseHeaders: [String: String] { ["RateLimit-Reset": "NaN"] }
}
