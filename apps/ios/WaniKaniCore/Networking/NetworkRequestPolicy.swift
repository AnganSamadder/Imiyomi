import Foundation

/// Identifies a process that must use only hermetic fixture dependencies.
public enum HermeticFixtureProcessBoundary {
    private static let fixtureArgumentPrefixes = ["-Fixture", "-UITest", "-UITesting"]
    private static let networkDenyAllEnvironmentKey = "WANIKANI_NETWORK_DENY_ALL"

    /// Returns `true` when command-line or environment state selects fixture composition.
    public static func isFixtureMode(
        arguments: [String],
        environment: [String: String]
    ) -> Bool {
        environment["WANIKANI_UI_TESTING"] == "1" ||
            arguments.contains { argument in
                fixtureArgumentPrefixes.contains { argument.hasPrefix($0) }
            }
    }

    /// Installs a second deny-all boundary for raw URL sessions in a fixture process.
    public static func installRawTransportTrapIfNeeded(
        arguments: [String],
        environment: [String: String]
    ) {
        guard isFixtureMode(arguments: arguments, environment: environment) else { return }
        precondition(
            rawTransportTrapInstallation,
            "Fixture isolation could not install the deny-all URL loading boundary."
        )
    }

    static func requiresNetworkDenial(
        arguments: [String],
        environment: [String: String]
    ) -> Bool {
        isFixtureMode(arguments: arguments, environment: environment) ||
            environment[networkDenyAllEnvironmentKey] == "1"
    }

    private static let rawTransportTrapInstallation: Bool = {
        URLProtocol.registerClass(HermeticFixtureDenyURLProtocol.self)
    }()
}

/// Every production dependency family that must fail before construction in fixture mode.
public enum ProductionDependencyKind: String, CaseIterable, Sendable {
    case rootRuntime
    case appContainer
    case authenticationManager
    case keychainWrapper
    case persistenceManager
    case sessionManager
    case themeController
    case preferencesManager
    case notificationManager
    case syncManager
    case waniKaniAPI
    case greasyForkAPI
    case urlSessionNetworkClient
    case policyEnforcedURLLoader
    case defaultCommunityAuthSessionStore
    case summaryRepository
    case assignmentRepository
    case subjectRepository
    case reviewRepository
    case dashboardRepository
    case reviewSessionRepository
    case lessonSessionRepository
    case subjectDetailRepository
    case subjectRelationsRepository
    case subjectProgressRepository
    case subjectStatisticsRepository
    case subjectBrowserRepository
    case settingsRepository
    case extraStudyRepository
    case reviewHistoryRepository
    case progressRepository
    case pendingReviewRepository
    case studyMaterialRepository
    case officialUsagePatternRepository
    case communityRepository
    case communityMutationRepository
    case discourseReadAPIClient
    case discourseAPIClient
    case communityActionService
    case linguisticEnrichmentManager
    case pitchAccentProvider
    case strokeOrderProvider
    case reviewPresentation
    case apiTokenValidator
    case appAuthenticationSession
    case systemAudioPlayer
}

/// Fail-stop guard placed before production dependency side effects.
public enum ProductionDependencyConstructionAudit {
    private final class State: @unchecked Sendable {
        private let lock = NSLock()
        private var fixtureBoundaryActive = false

        func activateFixtureBoundary() {
            lock.lock()
            fixtureBoundaryActive = true
            lock.unlock()
        }

        func isFixtureBoundaryActive() -> Bool {
            lock.lock()
            defer { lock.unlock() }
            return fixtureBoundaryActive
        }
    }

    private static let state = State()

    public enum Disposition: Equatable, Sendable {
        case allowed
        case blocked
    }

    public static func disposition(
        for dependency: ProductionDependencyKind,
        arguments: [String],
        environment: [String: String]
    ) -> Disposition {
        _ = dependency
        return HermeticFixtureProcessBoundary.isFixtureMode(
            arguments: arguments,
            environment: environment
        ) ? .blocked : .allowed
    }

    /// Activates the one-way process boundary for a real fixture app or a dedicated strict audit.
    public static func activateFixtureBoundaryIfNeeded(
        arguments: [String],
        environment: [String: String]
    ) {
        guard HermeticFixtureProcessBoundary.isFixtureMode(
            arguments: arguments,
            environment: environment
        ) else { return }

        let currentProcessIsFixture = HermeticFixtureProcessBoundary.isFixtureMode(
            arguments: ProcessInfo.processInfo.arguments,
            environment: ProcessInfo.processInfo.environment
        )
        guard currentProcessIsFixture || dedicatedStrictAuditBuildEnabled else { return }
        state.activateFixtureBoundary()
    }

    /// True only in the separately compiled strict fixture-audit test process.
    public static var dedicatedStrictAuditBuildEnabled: Bool {
        #if STRICT_FIXTURE_AUDIT
        true
        #else
        false
        #endif
    }

    /// Whether the current process has entered the one-way fixture construction boundary.
    public static var isFixtureBoundaryActive: Bool {
        state.isFixtureBoundaryActive()
    }

    public static func preconditionProductionMode(
        _ dependency: ProductionDependencyKind,
        file: StaticString = #fileID,
        line: UInt = #line
    ) {
        #if DEBUG
        let processDisposition = disposition(
            for: dependency,
            arguments: ProcessInfo.processInfo.arguments,
            environment: ProcessInfo.processInfo.environment
        )
        guard !isFixtureBoundaryActive, processDisposition == .allowed else {
            NetworkPolicyViolationRecorder.recordCurrentProcessViolation()
            preconditionFailure(
                "Fixture isolation blocked production dependency construction: \(dependency.rawValue)",
                file: file,
                line: line
            )
        }
        #endif
    }
}

private final class HermeticFixtureDenyURLProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool {
        let processIsFixture = HermeticFixtureProcessBoundary.isFixtureMode(
            arguments: ProcessInfo.processInfo.arguments,
            environment: ProcessInfo.processInfo.environment
        )
        guard (ProductionDependencyConstructionAudit.isFixtureBoundaryActive || processIsFixture),
              let url = request.url else {
            return false
        }
        return !url.isFileURL
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        NetworkPolicyViolationRecorder.recordCurrentProcessViolation()
        client?.urlProtocol(self, didFailWithError: NetworkError.requestBlockedByPolicy)
    }

    override func stopLoading() {}
}

public struct NetworkPolicyViolationRecorder: Sendable {
    private static let runIDEnvironmentKey = "WANIKANI_UI_TEST_RUN_ID"
    private static let directoryName = "WaniKaniUITesting"
    private static let markerPrefix = "network-policy-violation-"
    private static let markerContents = Data("blocked-external-request\n".utf8)

    static var currentMarkerURL: URL? {
        guard let runID = ProcessInfo.processInfo.environment[runIDEnvironmentKey],
              isValid(runID: runID),
              let applicationSupportDirectory = FileManager.default.urls(
                  for: .applicationSupportDirectory,
                  in: .userDomainMask
              ).first else {
            return nil
        }

        return applicationSupportDirectory
            .appendingPathComponent(directoryName, isDirectory: true)
            .appendingPathComponent("\(markerPrefix)\(runID).marker", isDirectory: false)
    }

    public static func recordCurrentProcessViolation() {
        guard let markerURL = currentMarkerURL else { return }

        try? FileManager.default.createDirectory(
            at: markerURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try? markerContents.write(to: markerURL, options: .atomic)
    }

    private static func isValid(runID: String) -> Bool {
        !runID.isEmpty &&
            runID.count <= 128 &&
            runID.range(of: "^[A-Za-z0-9._-]+$", options: .regularExpression) != nil
    }
}

/// Controls whether a network client may start URL loading.
public enum NetworkRequestPolicy: Equatable, Sendable {
    case allowAll
    case denyAll
    case currentProcess

    /// Resolves the effective policy without reading global process state.
    public static func resolved(
        arguments: [String],
        environment: [String: String]
    ) -> NetworkRequestPolicy {
        if HermeticFixtureProcessBoundary.requiresNetworkDenial(
            arguments: arguments,
            environment: environment
        ) {
            return .denyAll
        }
        return .allowAll
    }

    /// Rejects a request when the active policy does not permit URL loading.
    public func validate(_ request: URLRequest) throws {
        try validate(
            request,
            arguments: ProcessInfo.processInfo.arguments,
            environment: ProcessInfo.processInfo.environment
        )
    }

    /// Rejects a request using explicit process inputs for deterministic isolation checks.
    public func validate(
        _ request: URLRequest,
        arguments: [String],
        environment: [String: String]
    ) throws {
        // Local fixture and bundled-media playback never leaves the device, so it
        // remains safe when external traffic is disabled for deterministic UI runs.
        if request.url?.isFileURL == true {
            return
        }

        if ProductionDependencyConstructionAudit.isFixtureBoundaryActive ||
            HermeticFixtureProcessBoundary.requiresNetworkDenial(
                arguments: arguments,
                environment: environment
            ) {
            NetworkPolicyViolationRecorder.recordCurrentProcessViolation()
            throw NetworkError.requestBlockedByPolicy
        }

        switch self {
        case .allowAll:
            return
        case .denyAll:
            NetworkPolicyViolationRecorder.recordCurrentProcessViolation()
            throw NetworkError.requestBlockedByPolicy
        case .currentProcess:
            guard Self.resolved(
                arguments: arguments,
                environment: environment
            ) == .allowAll else {
                NetworkPolicyViolationRecorder.recordCurrentProcessViolation()
                throw NetworkError.requestBlockedByPolicy
            }
        }
    }
}
