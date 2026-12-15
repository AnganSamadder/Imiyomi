import Foundation
import Testing
@testable import WaniKaniCore

struct HermeticFixtureRootAdmissionTests {
    #if STRICT_FIXTURE_AUDIT
    @Test("Strict admission starts inside the real fixture host boundary")
    func strictHostIsFixtureBeforeExplicitRuntimeConstruction() throws {
        let arguments = ProcessInfo.processInfo.arguments
        let environment = ProcessInfo.processInfo.environment
        #expect(
            HermeticFixtureProcessBoundary.isFixtureMode(
                arguments: arguments,
                environment: environment
            )
        )
        #expect(ProductionDependencyConstructionAudit.dedicatedStrictAuditBuildEnabled)
        #expect(ProductionDependencyConstructionAudit.isFixtureBoundaryActive)

        let markerURL = try #require(NetworkPolicyViolationRecorder.currentMarkerURL)
        #expect(FileManager.default.fileExists(atPath: markerURL.path) == false)
    }
    #endif

    @Test("All raw IDs without behavior or credential evidence are rejected")
    func allCasesWithoutBehaviorOrCredentialCannotSelfCertify() {
        let adversarial = evidence(
            constructed: Set(HermeticFixtureRootFactoryID.allCases),
            exercised: [],
            fixtureCredentialReads: 0
        )

        #expect(
            throws: HermeticFixtureRootAdmissionError.missingExercise(
                Set(HermeticFixtureRootFactoryID.allCases)
            )
        ) {
            try HermeticFixtureRootAdmissionValidator.validate(adversarial)
        }
    }

    @Test("Complete IDs and behavior without a fixture credential read are rejected")
    func completeIDsWithoutCredentialCannotSelfCertify() {
        let all = Set(HermeticFixtureRootFactoryID.allCases)
        let adversarial = evidence(
            constructed: all,
            exercised: all,
            fixtureCredentialReads: 0
        )

        #expect(throws: HermeticFixtureRootAdmissionError.missingFixtureCredentialRead) {
            try HermeticFixtureRootAdmissionValidator.validate(adversarial)
        }
    }

    @Test("Missing newly required surfaces and catalog drift fail closed")
    func newSurfaceCoverageAndCatalogDriftFailClosed() {
        let missing = evidence()
        do {
            _ = try HermeticFixtureRootAdmissionValidator.validate(missing)
            Issue.record("Missing root evidence must fail admission.")
        } catch let error as HermeticFixtureRootAdmissionError {
            guard case .missingConstruction(let factories) = error else {
                Issue.record("Expected missing construction evidence, got \(error).")
                return
            }
            #expect(factories.contains(.subjectNavigationAccountScope))
            #expect(factories.contains(.lessonReplayRestorePersistence))
            #expect(factories.contains(.lessonReplaySavePersistence))
            #expect(factories.contains(.settingsEntitlement))
        } catch {
            Issue.record("Unexpected admission error: \(error).")
        }

        var rootSurface = Set(HermeticFixtureRootFactoryID.allCases.map(\.rawValue))
        rootSurface.remove(HermeticFixtureRootFactoryID.subjectNavigationAccountScope.rawValue)
        #expect(
            throws: HermeticFixtureRootAdmissionError.rootSurfaceCatalogMismatch(
                missing: [.subjectNavigationAccountScope],
                unexpected: []
            )
        ) {
            try HermeticFixtureRootAdmissionValidator.validateRootSurfaceCatalog(
                identifiers: rootSurface
            )
        }
    }

    @Test("Every prohibited evidence family outranks incomplete coverage")
    func prohibitedEvidenceFailsBeforeCoverage() {
        #expect(throws: HermeticFixtureRootAdmissionError.realCredentialRead(count: 1)) {
            try HermeticFixtureRootAdmissionValidator.validate(
                evidence(realCredentialReads: 1)
            )
        }
        #expect(
            throws: HermeticFixtureRootAdmissionError.productionDependencyConstructed(
                .authenticationManager
            )
        ) {
            try HermeticFixtureRootAdmissionValidator.validate(
                evidence(productionDependencies: [.authenticationManager])
            )
        }
        #expect(
            throws: HermeticFixtureRootAdmissionError.unexpectedExternalRequest(
                .init(method: "POST", path: "/fixture-admission-probe")
            )
        ) {
            try HermeticFixtureRootAdmissionValidator.validate(
                evidence(unexpectedRequests: [
                    .init(method: "POST", path: "/fixture-admission-probe")
                ])
            )
        }
        #expect(throws: HermeticFixtureRootAdmissionError.invalidCredentialReadCount) {
            try HermeticFixtureRootAdmissionValidator.validate(
                evidence(fixtureCredentialReads: -1)
            )
        }
    }

    private func evidence(
        constructed: Set<HermeticFixtureRootFactoryID> = [],
        exercised: Set<HermeticFixtureRootFactoryID> = [],
        fixtureCredentialReads: Int = 0,
        realCredentialReads: Int = 0,
        productionDependencies: [ProductionDependencyKind] = [],
        unexpectedRequests: [HermeticFixtureBlockedRequest] = []
    ) -> HermeticFixtureRootAdmissionEvidence {
        HermeticFixtureRootAdmissionEvidence(
            constructedFactories: constructed,
            exercisedFactories: exercised,
            fixtureCredentialReadCount: fixtureCredentialReads,
            realCredentialReadCount: realCredentialReads,
            productionDependencies: productionDependencies,
            unexpectedExternalRequests: unexpectedRequests,
            localMutations: []
        )
    }
}
