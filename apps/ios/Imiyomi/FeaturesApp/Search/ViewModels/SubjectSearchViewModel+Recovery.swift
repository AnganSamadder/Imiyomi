import Foundation
import WaniKaniCore

extension SubjectSearchViewModel {
    func publishRecoverySnapshot() {
        let failure: SubjectSearchFailure?
        switch state {
        case .failed(.unavailable):
            failure = nil
        case .failed(let currentFailure):
            failure = currentFailure
        case .idle, .shortQuery, .searching, .loaded, .empty:
            if case .rateLimited = pageFailure { failure = pageFailure } else { failure = nil }
        }

        let completedState: SubjectSearchRecoverySnapshot.CompletedState?
        switch state {
        case .loaded:
            completedState = .loaded
        case .empty:
            completedState = .empty
        case .searching:
            completedState = recoveredCompletedState
        case .idle, .shortQuery, .failed:
            completedState = nil
        }

        let nextSnapshot: SubjectSearchRecoverySnapshot?
        if query.isEmpty, submittedQuery.isEmpty, failure == nil, filter == .all {
            nextSnapshot = nil
        } else {
            let draftPreservesSubmittedOwner = recoveryDraftOwner(completedState: completedState)
            nextSnapshot = SubjectSearchRecoverySnapshot(
                query: query,
                submittedQuery: submittedQuery,
                failure: failure,
                retryAt: rateLimitRetryAt,
                completedState: completedState,
                draftPreservesSubmittedOwner: draftPreservesSubmittedOwner,
                filter: filter == .all ? nil : filter,
                submittedFilter: submittedFilter == .all ? nil : submittedFilter
            )
        }

        guard recoverySnapshot != nextSnapshot else { return }
        recoverySnapshot = nextSnapshot
        recoveryDidChange(nextSnapshot)
    }

    private func recoveryDraftOwner(
        completedState: SubjectSearchRecoverySnapshot.CompletedState?
    ) -> Bool? {
        guard completedState != nil, !submittedQuery.isEmpty else { return nil }
        return normalizedQuery(query) != normalizedQuery(submittedQuery) || filter != submittedFilter ? true : nil
    }

}
