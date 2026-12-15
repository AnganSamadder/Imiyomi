import Foundation

/// Every root construction or persistence surface required for fixture admission.
public enum HermeticFixtureRootFactoryID: String, CaseIterable, Codable, Hashable, Sendable {
    case authentication
    case onboardingProgress
    case theme
    case bootstrap
    case tokenValidator
    case pendingAuthenticationIntent
    case dashboard
    case reviews
    case lessons
    case lessonContentReplay
    case lessonReplayRestorePersistence
    case lessonReplaySavePersistence
    case progress
    case settings
    case settingsEntitlement
    case extraStudy
    case subjectCatalog
    case subjectSearch
    case subjectDetail
    case subjectNavigationCoordinator
    case subjectNavigationAccountScope
    case subjectNavigationCandidates
    case cachedContinuationPolicy
    case offlineReferenceBrowser
    case studyReminders
    case communityRepository
    case communityViewModel
    case communitySessionViewModel
    case communityAuthorizationBoundary
    case communityRevocationBoundary
    case reviewPresentation
    case audioPlayback
    case externalEffectsTransport
}

/// A local fixture mutation observed by the App module's private typed probe.
public struct HermeticFixtureAdmissionMutation: Equatable, Sendable {
    public let factory: HermeticFixtureRootFactoryID
    public let operation: String

    public init(factory: HermeticFixtureRootFactoryID, operation: String) {
        self.factory = factory
        self.operation = operation
    }
}

/// Immutable evidence issued by root-owned typed adapters after actual operations.
///
/// Core does not provide a recorder or an evidence-awarding API. The App module
/// owns the private ledger and submits only its final immutable value here.
public struct HermeticFixtureRootAdmissionEvidence: Equatable, Sendable {
    public let constructedFactories: Set<HermeticFixtureRootFactoryID>
    public let exercisedFactories: Set<HermeticFixtureRootFactoryID>
    public let fixtureCredentialReadCount: Int
    public let realCredentialReadCount: Int
    public let productionDependencies: [ProductionDependencyKind]
    public let unexpectedExternalRequests: [HermeticFixtureBlockedRequest]
    public let localMutations: [HermeticFixtureAdmissionMutation]

    public init(
        constructedFactories: Set<HermeticFixtureRootFactoryID>,
        exercisedFactories: Set<HermeticFixtureRootFactoryID>,
        fixtureCredentialReadCount: Int,
        realCredentialReadCount: Int,
        productionDependencies: [ProductionDependencyKind],
        unexpectedExternalRequests: [HermeticFixtureBlockedRequest],
        localMutations: [HermeticFixtureAdmissionMutation]
    ) {
        self.constructedFactories = constructedFactories
        self.exercisedFactories = exercisedFactories
        self.fixtureCredentialReadCount = fixtureCredentialReadCount
        self.realCredentialReadCount = realCredentialReadCount
        self.productionDependencies = productionDependencies
        self.unexpectedExternalRequests = unexpectedExternalRequests
        self.localMutations = localMutations
    }
}

/// Why immutable root evidence cannot be admitted as hermetic.
public enum HermeticFixtureRootAdmissionError: Error, Equatable, Sendable {
    case missingConstruction(Set<HermeticFixtureRootFactoryID>)
    case missingExercise(Set<HermeticFixtureRootFactoryID>)
    case missingFixtureCredentialRead
    case invalidCredentialReadCount
    case rootSurfaceCatalogMismatch(
        missing: Set<HermeticFixtureRootFactoryID>,
        unexpected: Set<String>
    )
    case realCredentialRead(count: Int)
    case productionDependencyConstructed(ProductionDependencyKind)
    case unexpectedExternalRequest(HermeticFixtureBlockedRequest)
}

/// Pure validation for evidence issued outside Core by typed root adapters.
public enum HermeticFixtureRootAdmissionValidator {
    public static func validate(
        _ evidence: HermeticFixtureRootAdmissionEvidence
    ) throws -> HermeticFixtureRootAdmissionEvidence {
        guard evidence.fixtureCredentialReadCount >= 0,
              evidence.realCredentialReadCount >= 0 else {
            throw HermeticFixtureRootAdmissionError.invalidCredentialReadCount
        }
        guard evidence.realCredentialReadCount == 0 else {
            throw HermeticFixtureRootAdmissionError.realCredentialRead(
                count: evidence.realCredentialReadCount
            )
        }
        if let dependency = evidence.productionDependencies.first {
            throw HermeticFixtureRootAdmissionError.productionDependencyConstructed(dependency)
        }
        if let request = evidence.unexpectedExternalRequests.first {
            throw HermeticFixtureRootAdmissionError.unexpectedExternalRequest(request)
        }

        let required = Set(HermeticFixtureRootFactoryID.allCases)
        let missingConstruction = required.subtracting(evidence.constructedFactories)
        guard missingConstruction.isEmpty else {
            throw HermeticFixtureRootAdmissionError.missingConstruction(missingConstruction)
        }
        let missingExercise = required.subtracting(evidence.exercisedFactories)
        guard missingExercise.isEmpty else {
            throw HermeticFixtureRootAdmissionError.missingExercise(missingExercise)
        }
        guard evidence.fixtureCredentialReadCount > 0 else {
            throw HermeticFixtureRootAdmissionError.missingFixtureCredentialRead
        }
        return evidence
    }

    /// Exact catalog seam for a root-owned runtime/protocol surface map.
    public static func validateRootSurfaceCatalog(
        identifiers: Set<String>
    ) throws {
        let expected = Set(HermeticFixtureRootFactoryID.allCases)
        let resolved = Set(identifiers.compactMap(HermeticFixtureRootFactoryID.init(rawValue:)))
        let unexpected = identifiers.subtracting(Set(expected.map(\.rawValue)))
        let missing = expected.subtracting(resolved)
        guard missing.isEmpty, unexpected.isEmpty else {
            throw HermeticFixtureRootAdmissionError.rootSurfaceCatalogMismatch(
                missing: missing,
                unexpected: unexpected
            )
        }
    }
}
