#if DEBUG
import SwiftUI
import WaniKaniCore

enum AccountFixtureScenario: String {
    case lessonsReady, lessonsEmpty, lessonsOfflineCache, lessonsWrongAccount
    case signedOut, connected, unfinishedStudy, unauthorized, suspended, offlineOnce, serverErrorOnce
    case rateLimitedOnce, localFailureOnce
    case searchResults, searchLarge, searchSuspended, searchFailure, searchCooldown, searchSaveFailure, searchDeleteFailure
    case todayCounts, todayEmpty, todayInitialFailure, todayRefreshFailure, todayCooldown, todayClock
    case todaySuspended, todayReplacement, todaySaveFailure, todayDeleteFailure

    var startsConnected: Bool {
        self == .connected || self == .unfinishedStudy || self == .localFailureOnce || rawValue.hasPrefix("today") || rawValue.hasPrefix("search") || rawValue.hasPrefix("lessons")
    }
}

extension AccountRuntime {
    static func fixture(arguments: [String], environment: [String: String]) -> AccountRuntime {
        precondition(ProductionDependencyConstructionAudit.isFixtureBoundaryActive)
        precondition(environment["WANIKANI_UI_TESTING"] == "1")
        precondition(environment["WANIKANI_NETWORK_DENY_ALL"] == "1")
        precondition(NetworkRequestPolicy.resolved(arguments: arguments, environment: environment) == .denyAll)
        let selectors = arguments.filter { $0.hasPrefix("-Fixture") || $0.hasPrefix("-UITest") }
        precondition(selectors == ["-UITesting", "-FixtureAccountScenario"], "Unknown fixture selector.")
        guard let index = arguments.firstIndex(of: "-FixtureAccountScenario"),
              arguments.indices.contains(index + 1),
              let scenario = AccountFixtureScenario(rawValue: arguments[index + 1]),
              let runID = environment["WANIKANI_UI_TEST_RUN_ID"], !runID.isEmpty, runID.count <= 128,
              runID.range(of: "^[A-Za-z0-9._-]+$", options: .regularExpression) != nil else {
            preconditionFailure("A supported fixture scenario and run ID are required.")
        }
        let session = AccountSessionState()
        let clearer = FixtureSessionClearer(session: session, failsOnce: scenario == .localFailureOnce)
        let failure: AuthenticationManager.FixtureCredentialFailure? = switch scenario {
        case .todaySaveFailure, .searchSaveFailure: .saveAfterInitialLogin
        case .todayDeleteFailure, .searchDeleteFailure: .deleteOnce
        default: nil
        }
        let authentication = AuthenticationManager.fixture(sessionManager: clearer, credentialFailure: failure)
        if scenario.startsConnected {
            precondition(authentication.login(apiKey: "fixture-initial-token") == .authenticated(accountChanged: false))
        }
        clearer.hasSavedWork = scenario == .unfinishedStudy
        let today = TodayFixtureController(scenario: scenario)
        let search = SearchFixtureController(scenario: scenario, clock: today.clock)
        let runtime = AccountRuntime(
            authentication: authentication, validator: FixtureAPITokenValidator(scenario: scenario),
            session: session, clock: today.clock,
            summaryRepository: { token in today.repository(for: token) },
            searchRepository: { token in search.repository(token: token) }, isFixture: true
        )
        if scenario.rawValue.hasPrefix("today") { runtime.todayFixture = today }
        if scenario.rawValue.hasPrefix("search") { runtime.searchFixture = search }
        if scenario.rawValue.hasPrefix("lessons") { runtime.lessonFixture = LessonFixtureController(scenario: scenario) }
        return runtime
    }
}

@MainActor
private final class FixtureSessionClearer: SessionClearing {
    func blocksLogin(replacingCredential: Bool) throws -> Bool {
        try hasSavedWork || session.blocksLogin(replacingCredential: replacingCredential)
    }

    let session: AccountSessionState
    var hasSavedWork = false
    private var failsOnce: Bool

    init(session: AccountSessionState, failsOnce: Bool) {
        self.session = session
        self.failsOnce = failsOnce
    }

    func clearSession() throws {
        try session.clearSession()
        hasSavedWork = false
        if failsOnce {
            failsOnce = false
            throw FixtureFailure.clear
        }
    }

    private enum FixtureFailure: Error { case clear }
}

private struct FixtureAPITokenValidator: APITokenValidating {
    let scenario: AccountFixtureScenario
    private let attempts = FixtureValidationAttempts()

    init(scenario: AccountFixtureScenario) { self.scenario = scenario }

    func validate(apiToken: String) async throws {
        switch scenario {
        case .unauthorized:
            throw NetworkError.unauthorized
        case .suspended:
            try await Task.sleep(nanoseconds: 3_600_000_000_000)
        case .offlineOnce:
            if await attempts.consumeFirst() { throw NetworkError.noConnection }
        case .serverErrorOnce:
            if await attempts.consumeFirst() { throw NetworkError.serverError(statusCode: 503) }
        case .rateLimitedOnce:
            if await attempts.consumeFirst() { throw NetworkError.rateLimited(retryAfter: 15) }
        case .lessonsReady, .lessonsEmpty, .lessonsOfflineCache, .lessonsWrongAccount,
             .signedOut, .connected, .unfinishedStudy, .localFailureOnce,
             .searchResults, .searchLarge, .searchSuspended, .searchFailure, .searchCooldown, .searchSaveFailure, .searchDeleteFailure,
             .todayCounts, .todayEmpty, .todayInitialFailure, .todayRefreshFailure, .todayCooldown, .todayClock,
             .todaySuspended, .todayReplacement, .todaySaveFailure, .todayDeleteFailure:
            break
        }
        if apiToken == "invalid-token" { throw NetworkError.unauthorized }
    }
}

private actor FixtureValidationAttempts {
    private var consumed = false

    func consumeFirst() -> Bool {
        guard !consumed else { return false }
        consumed = true
        return true
    }
}

/// DEBUG-only evidence read by UI tests in the application process.
struct FixtureIsolationStatusView: View {
    @State private var sample = 0
    @State private var sampledEvidence = "Not sampled"

    var body: some View {
        Button("Offline test account") {
            sampledEvidence = Self.evidence
            sample += 1
        }
        .font(.caption)
        .frame(minHeight: 44)
        .accessibilityIdentifier("fixture-isolation-status")
        .accessibilityValue("\(sample):\(sampledEvidence)")
        .accessibilityHint("Refreshes app-process isolation evidence.")
    }

    private static var evidence: String {
        let environment = ProcessInfo.processInfo.environment
        guard ProductionDependencyConstructionAudit.isFixtureBoundaryActive,
              environment["WANIKANI_NETWORK_DENY_ALL"] == "1",
              let runID = environment["WANIKANI_UI_TEST_RUN_ID"],
              let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        else { return "Fixture boundary missing" }
        let marker = support.appendingPathComponent("WaniKaniUITesting/network-policy-violation-\(runID).marker")
        return FileManager.default.fileExists(atPath: marker.path)
            ? "Network policy violation" : "Production blocked; network denied; no violations"
    }
}
#endif
