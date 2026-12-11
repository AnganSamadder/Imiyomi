import Foundation


struct CachedContinuationRecoveryPresentation: Equatable, Sendable {
    let availabilityTitle: String
    let availabilitySymbol: String
    let freshness: String
    let limitations: [String]
    let unavailableReason: String?
    let isEligible: Bool
    let continueAccessibilityHint: String

    init(
        policy: CachedContinuationPolicy,
        referenceDate: Date = Date()
    ) {
        let policyPresentation = policy.presentation(referenceDate: referenceDate)

        switch policy.state {
        case .fresh:
            availabilityTitle = "Cached snapshot available"
            availabilitySymbol = "checkmark.circle.fill"
        case .stale:
            availabilityTitle = "Older cached snapshot available"
            availabilitySymbol = "clock.badge.exclamationmark.fill"
        case .missingManifest, .missingSyncTime, .wrongAccount, .partial,
             .corrupt, .pendingMutation, .unreadable, .accessUnverified:
            availabilityTitle = "Cached snapshot unavailable"
            availabilitySymbol = "xmark.circle.fill"
        }

        freshness = policyPresentation.freshness
        limitations = policy.limitations
        unavailableReason = policyPresentation.unavailableReason
        isEligible = policy.isEligible
        continueAccessibilityHint = policy.isEligible
            ? "Opens this locally cached account snapshot in read-only mode."
            : policyPresentation.unavailableReason ?? "Cached data is unavailable."
    }
}

struct CachedContinuationRootPresentation: Equatable, Sendable {
    let syncFailure: RootBootstrapFailure
    let recovery: CachedContinuationRecoveryPresentation
    let cached: CachedContinuationPresentation

    var syncFailureMessage: String { syncFailure.message }

    init(
        syncFailure: RootBootstrapFailure,
        policy: CachedContinuationPolicy,
        referenceDate: Date
    ) {
        self.syncFailure = syncFailure
        recovery = CachedContinuationRecoveryPresentation(
            policy: policy,
            referenceDate: referenceDate
        )
        cached = policy.presentation(referenceDate: referenceDate)
    }
}

enum CachedContinuationTransitionDecision: Equatable, Sendable {
    case unavailable(CachedContinuationRootPresentation)
    case available(CachedReadOnlyAccountSnapshot, CachedContinuationRootPresentation)
}

enum CachedContinuationTransitionResolver {
    @MainActor
    static func reevaluate(
        syncFailure: RootBootstrapFailure,
        referenceDate: Date,
        policyProvider: @MainActor () -> CachedContinuationPolicy,
        authorize: @MainActor (CachedContinuationPolicy) -> Bool
    ) -> CachedContinuationTransitionDecision {
        let policy = policyProvider()
        let presentation = CachedContinuationRootPresentation(
            syncFailure: syncFailure,
            policy: policy,
            referenceDate: referenceDate
        )
        guard let snapshot = policy.snapshot, authorize(policy) else {
            return .unavailable(presentation)
        }
        return .available(snapshot, presentation)
    }
}
