import Foundation

public extension ReviewSessionSnapshot {
    /// Exact modern answer/Undo proof used before Next creates a transport journal.
    /// Existing journals keep their normal recovery paths; legacy or ambiguous work fails closed.
    func validateLocalFeedbackRecovery(
        pending: PendingReviewSnapshot,
        mutations: [ReviewMutationSnapshot]
    ) throws {
        guard version == Self.currentVersion, state == "ready", phase == "feedback",
              canUndo, lastAnswerCorrect == true, mutations.isEmpty,
              pending.isComplete, pendingCommitAssignmentID == pending.assignmentID,
              let current = currentItem, current.assignmentID == pending.assignmentID,
              ["Meaning", "Reading"].contains(current.questionType),
              let undo, undo.wasComplete,
              undo.previousSessionItem.assignmentID == pending.assignmentID,
              undo.previousPrompt.key == current.key, undo.restoredQueueItem.key == current.key,
              let attempt = attemptHistory.last, attempt.wasCorrect,
              attempt.assignmentID == pending.assignmentID, attempt.questionType == current.questionType,
              attempt.startingSRSStage == nil, attempt.endingSRSStage == nil,
              attempt.timestamp == pending.updatedAt,
              undo.previousAttemptCount == attemptHistory.count - 1,
              pending.hasReadings == undo.previousSessionItem.hasReadings,
              pending.incorrectMeaningAnswers == undo.previousSessionItem.incorrectMeaningAnswers,
              pending.incorrectReadingAnswers == undo.previousSessionItem.incorrectReadingAnswers,
              pending.meaningCompleted ==
                (undo.previousSessionItem.meaningCorrect || current.questionType == "Meaning"),
              pending.readingCompleted ==
                (undo.previousSessionItem.readingCorrect || current.questionType == "Reading") else {
            throw ReviewMutationError.journalMismatch
        }
        try validatePendingRecoveryIdentity(
            assignmentID: pending.assignmentID, subjectID: pending.subjectID, subjectType: pending.subjectType
        )
    }
}
