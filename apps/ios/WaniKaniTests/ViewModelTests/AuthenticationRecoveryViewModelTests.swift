import XCTest
@testable import WaniKani
import WaniKaniCore

@MainActor
final class AuthenticationRecoveryViewModelTests: XCTestCase {
    func test_cachedContinuationPresentation_whenFresh_exposesAgeLimitsAndEnabledAction() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let presentation = CachedContinuationRecoveryPresentation(
            policy: cachedPolicy(
                state: .fresh,
                lastSyncDate: now.addingTimeInterval(-5 * 60),
                limitations: [
                    "Cached mode is read-only.",
                    "It never refreshes data or submits study changes."
                ],
                includesSnapshot: true
            ),
            referenceDate: now
        )

        XCTAssertEqual(presentation.availabilityTitle, "Cached snapshot available")
        XCTAssertEqual(presentation.freshness, "Last synced 5 minutes ago.")
        XCTAssertEqual(
            presentation.limitations,
            [
                "Cached mode is read-only.",
                "It never refreshes data or submits study changes."
            ]
        )
        XCTAssertNil(presentation.unavailableReason)
        XCTAssertTrue(presentation.isEligible)
        XCTAssertEqual(
            presentation.continueAccessibilityHint,
            "Opens this locally cached account snapshot in read-only mode."
        )
    }

    func test_cachedContinuationPresentation_whenStale_distinguishesOlderSnapshot() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let staleLimitation = "This cache is more than 24 hours old and may be substantially out of date."
        let presentation = CachedContinuationRecoveryPresentation(
            policy: cachedPolicy(
                state: .stale,
                lastSyncDate: now.addingTimeInterval(-2 * 86_400),
                limitations: [staleLimitation, "Cached mode is read-only."],
                includesSnapshot: true
            ),
            referenceDate: now
        )

        XCTAssertEqual(presentation.availabilityTitle, "Older cached snapshot available")
        XCTAssertEqual(presentation.freshness, "Last synced 2 days ago.")
        XCTAssertEqual(presentation.limitations.first, staleLimitation)
        XCTAssertTrue(presentation.isEligible)
    }

    func test_cachedContinuationPresentation_whenIneligible_disablesActionAndExplainsReason() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let states: [CachedContinuationState] = [
            .missingManifest,
            .missingSyncTime,
            .wrongAccount,
            .partial,
            .corrupt,
            .pendingMutation,
            .unreadable
        ]

        for state in states {
            let policy = cachedPolicy(
                state: state,
                lastSyncDate: state == .missingManifest || state == .missingSyncTime
                    ? nil
                    : now.addingTimeInterval(-300),
                limitations: ["Cached mode is read-only."],
                includesSnapshot: false
            )
            let presentation = CachedContinuationRecoveryPresentation(
                policy: policy,
                referenceDate: now
            )

            XCTAssertEqual(presentation.availabilityTitle, "Cached snapshot unavailable")
            XCTAssertFalse(presentation.isEligible)
            XCTAssertNotNil(presentation.unavailableReason)
            XCTAssertEqual(
                presentation.continueAccessibilityHint,
                presentation.unavailableReason,
                "The disabled action must announce the visible reason for \(state)."
            )
        }
    }

    func test_cachedContinuationRootPresentation_retainsFailureAndUsesOneFreshnessReference() {
        let referenceDate = Date(timeIntervalSince1970: 1_800_000_000)
        let policy = cachedPolicy(
            state: .fresh,
            lastSyncDate: referenceDate.addingTimeInterval(-59),
            limitations: ["Cached mode is read-only."],
            includesSnapshot: true
        )

        let presentation = CachedContinuationRootPresentation(
            syncFailure: RootBootstrapFailure(
                kind: .server(statusCode: 503),
                message: "The server is temporarily unavailable."
            ),
            policy: policy,
            referenceDate: referenceDate
        )

        XCTAssertEqual(presentation.syncFailure.kind, .server(statusCode: 503))
        XCTAssertEqual(
            presentation.syncFailureMessage,
            "The server is temporarily unavailable."
        )
        XCTAssertEqual(
            presentation.recovery.freshness,
            presentation.cached.freshness
        )
        XCTAssertEqual(
            presentation.cached.freshness,
            "Last synced less than a minute ago."
        )
    }

    func test_cachedContinuationTransition_rechecksPolicyAndReturnsRefreshedUnavailableState() {
        let referenceDate = Date(timeIntervalSince1970: 1_800_000_000)
        let failure = RootBootstrapFailure(kind: .offline, message: "No connection.")
        let freshPolicy = cachedPolicy(
            state: .fresh,
            lastSyncDate: referenceDate.addingTimeInterval(-120),
            limitations: ["Cached mode is read-only."],
            includesSnapshot: true
        )
        let pendingPolicy = cachedPolicy(
            state: .pendingMutation,
            lastSyncDate: referenceDate.addingTimeInterval(-120),
            limitations: ["Cached mode is read-only."],
            includesSnapshot: false
        )
        var policies = [freshPolicy, pendingPolicy]
        var authorizedPolicies: [CachedContinuationPolicy] = []

        let first = CachedContinuationTransitionResolver.reevaluate(
            syncFailure: failure,
            referenceDate: referenceDate,
            policyProvider: { policies.removeFirst() },
            authorize: {
                authorizedPolicies.append($0)
                return $0.isEligible
            }
        )
        let second = CachedContinuationTransitionResolver.reevaluate(
            syncFailure: failure,
            referenceDate: referenceDate,
            policyProvider: { policies.removeFirst() },
            authorize: {
                authorizedPolicies.append($0)
                return $0.isEligible
            }
        )

        guard case .available = first else {
            return XCTFail("The fresh reevaluation should allow cached continuation.")
        }
        guard case .unavailable(let presentation) = second else {
            return XCTFail("The pending-mutation reevaluation should refresh the failure UI.")
        }
        XCTAssertTrue(policies.isEmpty, "Each transition attempt must fetch a fresh policy.")
        XCTAssertEqual(
            authorizedPolicies,
            [freshPolicy],
            "An ineligible policy must not be recorded as an authorized continuation."
        )
        XCTAssertFalse(presentation.recovery.isEligible)
        XCTAssertEqual(
            presentation.recovery.unavailableReason,
            "Cached mode is unavailable while local study changes are pending."
        )
        XCTAssertEqual(presentation.syncFailure, failure)
    }

    private func cachedPolicy(
        state: CachedContinuationState,
        lastSyncDate: Date?,
        limitations: [String],
        includesSnapshot: Bool
    ) -> CachedContinuationPolicy {
        CachedContinuationPolicy(
            state: state,
            lastSyncDate: lastSyncDate,
            limitations: limitations,
            snapshot: includesSnapshot
                ? CachedReadOnlyAccountSnapshot(
                    currentLevel: 12,
                    subjectCount: 1,
                    assignmentCount: 1,
                    successfulSyncAt: lastSyncDate ?? Date(timeIntervalSince1970: 1_800_000_000),
                    subjects: [
                        CachedSubjectDisplay(
                            id: 1,
                            object: "radical",
                            characters: "一",
                            primaryMeaning: "Ground"
                        )
                    ]
                )
                : nil
        )
    }
}
