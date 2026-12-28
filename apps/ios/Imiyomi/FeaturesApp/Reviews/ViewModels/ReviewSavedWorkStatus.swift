import Foundation
import WaniKaniCore

/// A saved session can include the current prompt for work that wasn't archived.
struct ReviewSavedWorkSession {
    let archive: ReviewRecoveryQuarantine
    let snapshot: ReviewSessionSnapshot?

    init(_ archive: ReviewRecoveryQuarantine) {
        self.archive = archive
        snapshot = archive.originalSession.flatMap { evidence in
            guard ReviewSessionSnapshot.isKnownVersion(evidence.version),
                  let session = try? JSONDecoder().decode(ReviewSessionSnapshot.self, from: evidence.snapshotData),
                  session.version == evidence.version else { return nil }
            return session
        }
    }

    var draftDescription: String? {
        guard let snapshot, !snapshot.userAnswer.isEmpty, let prompt = snapshot.currentItem,
              archive.selections.contains(where: { $0.assignmentID == prompt.assignmentID }) else { return nil }
        // Feedback keeps the graded text in the field. A later draft can have identical spelling.
        if snapshot.phase == ReviewSessionViewModel.ReviewPhase.feedback.rawValue,
           let last = snapshot.attemptHistory.last,
           last.assignmentID == prompt.assignmentID, last.subjectID == prompt.subjectID,
           last.questionType == prompt.questionType, last.wasCorrect == snapshot.lastAnswerCorrect,
           last.userAnswer == snapshot.userAnswer {
            return nil
        }
        return "Assignment \(prompt.assignmentID) · \(prompt.questionType)\nSaved answer or draft: \(snapshot.userAnswer)"
    }

    func status(for assignmentID: Int) -> ReviewSavedWorkStatus {
        let canVerifyFeedback = archive.deferredThrough == nil
            && archive.originalSession?.updatedAt == snapshot?.savedAt
            && archive.selections.contains { $0.assignmentID == assignmentID }
        return .archived(
            assignmentID: assignmentID, mutations: archive.mutations, pending: archive.pendingReviews,
            session: canVerifyFeedback ? snapshot : nil
        )
    }
}

/// A historical result. Only a separate, currently available check can inspect the due date.
enum ReviewSavedWorkStatus: Equatable {
    case localOnly, waiting, synced, scheduleChanged, needsReview
    case unconfirmed(canCheck: Bool), returnedToReviews
    case incomplete, prepared, notAccepted, denied, unknown

    static func offline(
        _ status: OfflineReviewSyncStatus, availability: OfflineStudyAvailability, checkAvailable: Bool
    ) -> Self {
        switch status {
        case .waiting: availability == .enabled ? .waiting : .localOnly
        case .synced: .synced
        case .scheduleChanged: .scheduleChanged
        case .needsReview: .needsReview
        case .unconfirmed: .unconfirmed(canCheck: availability == .enabled && checkAvailable)
        case .unconfirmedReviewAvailable: .returnedToReviews
        }
    }

    /// An archive captures the whole session, including journals for other assignments.
    static func archived(
        assignmentID: Int, mutations: [ReviewRecoveryMutationEvidence], pending: [ReviewRecoveryPendingEvidence],
        session: ReviewSessionSnapshot? = nil
    ) -> Self {
        let matches = mutations.filter { $0.assignmentID == assignmentID }
        let records = pending.filter { $0.assignmentID == assignmentID }
        guard records.count <= 1 else { return .unknown }
        let progress = records.first
        if let progress,
           !progress.meaningCompleted || (progress.hasReadings && !progress.readingCompleted) {
            return matches.isEmpty ? .incomplete : .unknown
        }
        // Even another assignment’s journal rules out the local feedback proof.
        if mutations.isEmpty, let progress, let session, let prompt = session.currentItem,
           progress.originalSRSStage == prompt.srsStage, progress.originalAvailableAt == prompt.availableAt {
            let local = PendingReviewSnapshot(
                assignmentID: progress.assignmentID, subjectID: progress.subjectID, subjectType: progress.subjectType,
                hasReadings: progress.hasReadings, meaningCompleted: progress.meaningCompleted,
                readingCompleted: progress.readingCompleted, incorrectMeaningAnswers: progress.incorrectMeaningAnswers,
                incorrectReadingAnswers: progress.incorrectReadingAnswers, updatedAt: progress.updatedAt,
                originalAvailableAt: progress.originalAvailableAt, originalSRSStage: progress.originalSRSStage
            )
            do {
                try session.validateLocalFeedbackRecovery(pending: local, mutations: [])
                return .prepared
            } catch { return .unknown }
        }
        guard matches.count == 1, let evidence = matches.first,
              evidence.version == ReviewMutationSnapshot.currentVersion,
              let phase = ReviewMutationPhase(rawValue: evidence.phase),
              let payload = try? JSONDecoder().decode(ReviewMutationPayload.self, from: evidence.payloadData),
              payload.assignmentID == assignmentID else { return .unknown }

        if let progress {
            guard progress.subjectID == payload.subjectID, progress.subjectType == payload.subjectType,
                  progress.updatedAt == payload.createdAt,
                  progress.incorrectMeaningAnswers == payload.incorrectMeaningAnswers,
                  progress.incorrectReadingAnswers == payload.incorrectReadingAnswers else { return .unknown }
        }
        if let data = evidence.acceptedResultData {
            guard phase == .accepted,
                  let receipt = try? JSONDecoder().decode(ReviewMutationAcceptedResult.self, from: data),
                  receipt.isCoherent(with: payload) else { return .unknown }
            return .synced
        }
        switch phase {
        case .prepared: return .prepared
        case .reconciliationRequired: return .unconfirmed(canCheck: false)
        case .accepted: return .unknown
        case .retryable:
            let mutation = ReviewMutationSnapshot(
                payload: payload, phase: phase, statusMessage: evidence.statusMessage,
                retryAvailableAt: evidence.retryAvailableAt, updatedAt: evidence.updatedAt
            )
            return mutation.submissionDeferral == .denied ? .denied : .notAccepted
        }
    }

    var title: String {
        switch self {
        case .localOnly: "Saved on this device"
        case .waiting: "Waiting to sync"
        case .synced: "Synced to WaniKani"
        case .scheduleChanged: "Review schedule changed"
        case .unconfirmed: "Upload could not be confirmed"
        case .returnedToReviews: "Upload unconfirmed · returned to Reviews"
        case .needsReview: "Could not sync this answer"
        case .incomplete: "Unfinished on this device"
        case .prepared: "Saved before submission"
        case .notAccepted: "Review wasn’t accepted"
        case .denied: "WaniKani denied permission"
        case .unknown: "Submission status unknown"
        }
    }

    var guidance: String {
        switch self {
        case .localOnly:
            "No confirmation is saved. This version won’t sync older offline reviews. Check your progress on WaniKani."
        case .waiting:
            "Imiyomi has no confirmation yet. Reconnect and open Reviews to check sync progress."
        case .synced:
            "WaniKani confirmed this review. No further action is needed."
        case .scheduleChanged:
            "A schedule change doesn’t confirm this answer. Check what’s due on WaniKani."
        case .unconfirmed(true):
            "Check Status looks for a due card without resending your answer. It can return the card to Reviews."
        case .unconfirmed(false), .unknown, .needsReview:
            "Check your progress on WaniKani before answering again. If you’re unsure, leave this record in place."
        case .returnedToReviews:
            "The original result is still unknown. Answer the card as a new review if it’s still due."
        case .incomplete:
            "This partial review won’t be sent. Follow the current schedule in Reviews."
        case .prepared, .notAccepted:
            "This archived review won’t be sent. Follow the current schedule in Reviews."
        case .denied:
            "Complete the review on WaniKani if it’s still due. Imiyomi won’t resend this answer."
        }
    }
}
