import Foundation

public extension ReviewRecoveryQuarantineRequest {
    /// Filters only explicitly selected stale assignments. No scheduler runs here.
    static func successor(
        from session: ReviewSessionSnapshot,
        removing assignmentIDs: Set<Int>,
        pendingReviews: [PendingReviewSnapshot],
        savedAt: Date
    ) -> ReviewSessionSnapshot {
        let staleCurrent = session.currentItem.map { assignmentIDs.contains($0.assignmentID) } ?? false
        let retainedPending = pendingReviews.filter { !assignmentIDs.contains($0.assignmentID) }
        let pendingCommit = session.pendingCommitAssignmentID.flatMap { assignmentIDs.contains($0) ? nil : $0 }
        let wrapIDs = session.wrapUpAssignmentIDs.map { $0.filter { !assignmentIDs.contains($0) } }
        let outstanding = outstandingAssignments(
            in: session, removing: assignmentIDs, pending: retainedPending
        )
        let wrapRemaining = wrapIDs.map { Set($0).intersection(outstanding).count }
            ?? min(max(0, session.wrapUpRemainingCount), outstanding.count)
        // Keep the exhausted boundary until load returns to Today. Disabling here
        // would silently resume work outside the selected batch after a crash.
        let wrapEnabled = session.isWrapUpEnabled
        return ReviewSessionSnapshot(
            version: session.version,
            state: staleCurrent ? "rebuildAfterQuarantine" : session.state,
            stateMessage: staleCurrent ? nil : session.stateMessage,
            phase: staleCurrent ? "answering" : session.phase,
            queuePolicy: session.queuePolicy,
            currentItem: staleCurrent ? nil : session.currentItem,
            currentPromptSource: staleCurrent ? nil : session.currentPromptSource,
            unseenQueue: session.unseenQueue.filter { !assignmentIDs.contains($0.assignmentID) },
            activeQueue: session.activeQueue.filter { !assignmentIDs.contains($0.assignmentID) },
            readyOrder: session.readyOrder.filter { !assignmentIDs.contains($0.assignmentID) },
            delayedOrder: session.delayedOrder?.filter { !assignmentIDs.contains($0.assignmentID) },
            sessionItems: session.sessionItems.filter { !assignmentIDs.contains($0.assignmentID) },
            stepCount: session.stepCount,
            userAnswer: staleCurrent ? "" : session.userAnswer,
            lastAnswerCorrect: staleCurrent ? nil : session.lastAnswerCorrect,
            answerFeedbackHint: staleCurrent ? nil : session.answerFeedbackHint,
            submissionError: staleCurrent ? nil : session.submissionError,
            retryAvailableAt: session.retryAvailableAt,
            pendingCommitAssignmentID: pendingCommit,
            attemptHistory: session.attemptHistory,
            undo: nil, canUndo: false, isRetryingUndoPersistence: false,
            isWrapUpEnabled: wrapEnabled,
            wrapUpRemainingCount: wrapEnabled ? wrapRemaining : 0,
            wrapUpAssignmentIDs: wrapEnabled && wrapIDs?.isEmpty == false ? wrapIDs : nil,
            timerModeEnabled: session.timerModeEnabled,
            pendingHalfCompletionCount: retainedPending.filter(\.isHalfComplete).count,
            pronunciationRandomOffset: session.pronunciationRandomOffset,
            queueRandomState: session.queueRandomState,
            reviewPromptOrder: session.reviewPromptOrder,
            localResourceBundle: session.localResourceBundle,
            quarantinedAttemptIDs: Set(session.quarantinedAttemptIDs ?? []).union(
                session.attemptHistory.filter { assignmentIDs.contains($0.assignmentID) }.map(\.id)
            ).sorted { $0.uuidString < $1.uuidString },
            needsQueueRebuildAfterQuarantine: true,
            savedAt: savedAt
        )
    }

    private static func outstandingAssignments(
        in session: ReviewSessionSnapshot, removing assignmentIDs: Set<Int>, pending: [PendingReviewSnapshot]
    ) -> Set<Int> {
        let unfinishedIDs = Set(session.sessionItems.map(\.assignmentID))
        let currentOutstanding = session.currentItem.flatMap { item -> Int? in
            unfinishedIDs.contains(item.assignmentID) || pending.contains {
                $0.assignmentID == item.assignmentID
            } ? item.assignmentID : nil
        }
        return Set(session.unseenQueue.map(\.assignmentID) + session.activeQueue.map(\.assignmentID))
            .union(currentOutstanding.map { [$0] } ?? [])
            .union(pending.map(\.assignmentID))
            .union(session.sessionItems.filter {
                !$0.meaningCorrect || ($0.hasReadings && !$0.readingCorrect)
            }.map(\.assignmentID))
            .subtracting(assignmentIDs)
    }
}
