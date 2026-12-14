import Foundation

// MARK: - Review

public struct Review: Codable, Equatable, Identifiable, Sendable {
    public let id: Int
    public let object: String
    public let url: String
    public let dataUpdatedAt: Date?
    public let data: ReviewData

    private enum CodingKeys: String, CodingKey {
        case id, object, url
        case dataUpdatedAt = "data_updated_at"
        case data
    }

    public init(id: Int, object: String, url: String, dataUpdatedAt: Date?, data: ReviewData) {
        self.id = id
        self.object = object
        self.url = url
        self.dataUpdatedAt = dataUpdatedAt
        self.data = data
    }
}

public struct ReviewData: Codable, Equatable, Sendable {
    public let createdAt: Date
    public let assignmentID: Int
    public let subjectID: Int
    public let spacedRepetitionSystemID: Int
    public let startingSRSStage: Int
    public let endingSRSStage: Int
    public let incorrectMeaningAnswers: Int
    public let incorrectReadingAnswers: Int

    public var isCorrect: Bool {
        incorrectMeaningAnswers == 0 && incorrectReadingAnswers == 0
    }

    public var totalIncorrect: Int {
        incorrectMeaningAnswers + incorrectReadingAnswers
    }

    public var didLevelUp: Bool {
        endingSRSStage > startingSRSStage
    }

    public var didLevelDown: Bool {
        endingSRSStage < startingSRSStage
    }

    private enum CodingKeys: String, CodingKey {
        case createdAt = "created_at"
        case assignmentID = "assignment_id"
        case subjectID = "subject_id"
        case spacedRepetitionSystemID = "spaced_repetition_system_id"
        case startingSRSStage = "starting_srs_stage"
        case endingSRSStage = "ending_srs_stage"
        case incorrectMeaningAnswers = "incorrect_meaning_answers"
        case incorrectReadingAnswers = "incorrect_reading_answers"
    }

    public init(
        createdAt: Date,
        assignmentID: Int,
        subjectID: Int,
        spacedRepetitionSystemID: Int,
        startingSRSStage: Int,
        endingSRSStage: Int,
        incorrectMeaningAnswers: Int,
        incorrectReadingAnswers: Int
    ) {
        self.createdAt = createdAt
        self.assignmentID = assignmentID
        self.subjectID = subjectID
        self.spacedRepetitionSystemID = spacedRepetitionSystemID
        self.startingSRSStage = startingSRSStage
        self.endingSRSStage = endingSRSStage
        self.incorrectMeaningAnswers = incorrectMeaningAnswers
        self.incorrectReadingAnswers = incorrectReadingAnswers
    }
}

/// The durable state returned by WaniKani after a review submission.
public struct ReviewSubmission: Codable, Equatable, @unchecked Sendable {
    public let review: Review
    public let updatedAssignment: Assignment

    public init(review: Review, updatedAssignment: Assignment) {
        self.review = review
        self.updatedAssignment = updatedAssignment
    }
}

// MARK: - Durable Review mutation

/// The immutable fields used to create one WaniKani Review.
///
/// A payload is frozen when the final local answer is saved. Retrying or
/// restoring must reuse these exact values, especially `createdAt`.
public struct ReviewMutationPayload: Codable, Equatable, Hashable, Sendable {
    public let assignmentID: Int
    public let subjectID: Int
    public let subjectType: String
    public let incorrectMeaningAnswers: Int
    public let incorrectReadingAnswers: Int
    public let createdAt: Date

    public init(
        assignmentID: Int,
        subjectID: Int,
        subjectType: String,
        incorrectMeaningAnswers: Int,
        incorrectReadingAnswers: Int,
        createdAt: Date
    ) {
        self.assignmentID = assignmentID
        self.subjectID = subjectID
        self.subjectType = subjectType
        self.incorrectMeaningAnswers = incorrectMeaningAnswers
        self.incorrectReadingAnswers = incorrectReadingAnswers
        self.createdAt = createdAt
    }
}

/// The canonical timestamp representation used by the frozen Review POST.
/// Keep this shared with response validation: formatting drops Date precision.
enum ReviewRequestTimestamp {
    static func string(from date: Date) -> String {
        formatter().string(from: date)
    }

    static func wireDate(from date: Date) -> Date? {
        let formatter = formatter()
        return formatter.date(from: formatter.string(from: date))
    }

    static func matches(_ returnedDate: Date, frozenDate: Date) -> Bool {
        // Existing journals and fixtures may retain the original Date directly.
        if returnedDate == frozenDate { return true }
        // Accept only the exact decoded wire value, not other dates that round
        // into the same millisecond or fall within a general time tolerance.
        guard let wireDate = wireDate(from: frozenDate) else { return false }
        return returnedDate == wireDate
    }

    private static func formatter() -> ISO8601DateFormatter {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter
    }
}

/// A mutation phase determines whether another POST is ever safe.
public enum ReviewMutationPhase: String, Codable, Equatable, Sendable {
    /// Frozen locally and not yet passed to transport.
    case prepared
    /// Transport is known not to have sent the request, or a trusted read proved
    /// it was not accepted. Only this state can be explicitly retried.
    case retryable
    /// The request may have reached WaniKani. POST is prohibited until a trusted
    /// read proves non-acceptance.
    case reconciliationRequired
    /// WaniKani acceptance is known. Only local finalization may be retried.
    case accepted
}

/// The received server result retained until local journal finalization succeeds.
public struct ReviewMutationAcceptedResult: Codable, Equatable, @unchecked Sendable {
    public let review: Review
    public let updatedAssignment: Assignment?

    public init(review: Review, updatedAssignment: Assignment?) {
        self.review = review
        self.updatedAssignment = updatedAssignment
    }

    /// Returns whether the accepted resources belong to the exact frozen POST
    /// payload. Callers must fail closed before persisting or presenting an
    /// accepted phase when this identity contract does not hold.
    public func isCoherent(with payload: ReviewMutationPayload) -> Bool {
        let reviewData = review.data
        guard reviewData.assignmentID == payload.assignmentID,
              reviewData.subjectID == payload.subjectID,
              ReviewRequestTimestamp.matches(reviewData.createdAt, frozenDate: payload.createdAt),
              reviewData.incorrectMeaningAnswers == payload.incorrectMeaningAnswers,
              reviewData.incorrectReadingAnswers == payload.incorrectReadingAnswers else {
            return false
        }
        guard let updatedAssignment else { return true }
        return updatedAssignment.id == payload.assignmentID &&
            updatedAssignment.data.subjectID == payload.subjectID &&
            updatedAssignment.data.subjectType.rawValue == payload.subjectType
    }
}

/// Versioned durable journal entry for one outbound Review mutation.
public struct ReviewMutationSnapshot: Codable, Equatable, @unchecked Sendable {
    public static let currentVersion = 1

    public let version: Int
    public let payload: ReviewMutationPayload
    public let phase: ReviewMutationPhase
    public let acceptedResult: ReviewMutationAcceptedResult?
    public let statusMessage: String?
    public let retryAvailableAt: Date?
    public let updatedAt: Date

    public init(
        version: Int = Self.currentVersion,
        payload: ReviewMutationPayload,
        phase: ReviewMutationPhase,
        acceptedResult: ReviewMutationAcceptedResult? = nil,
        statusMessage: String? = nil,
        retryAvailableAt: Date? = nil,
        updatedAt: Date
    ) {
        self.version = version
        self.payload = payload
        self.phase = phase
        self.acceptedResult = acceptedResult
        self.statusMessage = statusMessage
        self.retryAvailableAt = retryAvailableAt
        self.updatedAt = updatedAt
    }

    public static func prepared(
        _ payload: ReviewMutationPayload,
        updatedAt: Date
    ) -> ReviewMutationSnapshot {
        ReviewMutationSnapshot(payload: payload, phase: .prepared, updatedAt: updatedAt)
    }

    public func transitioning(
        to phase: ReviewMutationPhase,
        acceptedResult: ReviewMutationAcceptedResult? = nil,
        statusMessage: String? = nil,
        retryAvailableAt: Date? = nil,
        updatedAt: Date
    ) -> ReviewMutationSnapshot {
        ReviewMutationSnapshot(
            version: version,
            payload: payload,
            phase: phase,
            acceptedResult: acceptedResult,
            statusMessage: statusMessage,
            retryAvailableAt: retryAvailableAt,
            updatedAt: updatedAt
        )
    }
}

/// Result of the mutation transport boundary after its durable phase is saved.
public enum ReviewMutationSubmissionResult: Equatable, @unchecked Sendable {
    case accepted(ReviewMutationSnapshot)
    case retryable(ReviewMutationSnapshot)
    case reconciliationRequired(ReviewMutationSnapshot)
}

/// Result of a read-only reconciliation attempt.
public enum ReviewMutationReconciliationResult: Equatable, @unchecked Sendable {
    case accepted(ReviewMutationSnapshot)
    case notAccepted(ReviewMutationSnapshot)
    case unknown(ReviewMutationSnapshot)
}

/// Safety failures raised before a Review POST can be attempted.
public enum ReviewMutationError: LocalizedError, Equatable, Sendable {
    case unsupportedVersion(Int)
    case postForbidden(ReviewMutationPhase)
    case missingAcceptedResult
    case journalMissing(Int)
    case journalMismatch
    case journalUnsupported

    public var errorDescription: String? {
        switch self {
        case .unsupportedVersion(let version):
            "Review recovery data version \(version) is not supported. No review was sent."
        case .postForbidden:
            "This review cannot be sent again until its server status is known."
        case .missingAcceptedResult:
            "The accepted review result is unavailable for local finalization."
        case .journalMissing(let assignmentID):
            "The durable Review journal for assignment \(assignmentID) is unavailable. No review was sent."
        case .journalMismatch:
            "The durable Review journal changed. Reload its current state before continuing."
        case .journalUnsupported:
            "This Review repository does not provide durable mutation and session recovery. No review was sent."
        }
    }
}

/// `POST /reviews` differs from a standard resource envelope because it also
/// returns the assignment state that must replace the locally cached value.
public struct ReviewSubmissionResponse: Decodable, Equatable {
    public let id: Int
    public let object: String
    public let url: String
    public let dataUpdatedAt: Date?
    public let data: ReviewData
    public let resourcesUpdated: ReviewResourcesUpdated

    private enum CodingKeys: String, CodingKey {
        case id, object, url, data
        case dataUpdatedAt = "data_updated_at"
        case resourcesUpdated = "resources_updated"
    }

    public init(
        id: Int,
        object: String,
        url: String,
        dataUpdatedAt: Date?,
        data: ReviewData,
        resourcesUpdated: ReviewResourcesUpdated
    ) {
        self.id = id
        self.object = object
        self.url = url
        self.dataUpdatedAt = dataUpdatedAt
        self.data = data
        self.resourcesUpdated = resourcesUpdated
    }

    public var submission: ReviewSubmission {
        ReviewSubmission(
            review: Review(
                id: id,
                object: object,
                url: url,
                dataUpdatedAt: dataUpdatedAt,
                data: data
            ),
            updatedAssignment: resourcesUpdated.assignment
        )
    }
}

public struct ReviewResourcesUpdated: Decodable, Equatable {
    public let assignment: Assignment

    public init(assignment: Assignment) {
        self.assignment = assignment
    }
}
