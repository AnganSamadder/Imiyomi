import Foundation

/// Fail-closed identity and receipt errors in a local fixture account projection.
public enum HermeticFixtureAccountProjectionError: Error, Equatable, Sendable {
    case duplicateSubjectID(Int)
    case duplicateAssignmentID(Int)
    case duplicateAssignmentSubjectID(Int)
    case assignmentSubjectMismatch(Int)
    case unknownAssignment(Int)
    case assignmentIdentityMismatch(Int)
    case reviewAssignmentMismatch(Int)
    case reviewEndingStageMismatch(Int)
    case conflictingReview(Int)
    case missingAppliedReceipt(Int)
}

/// Checked, fixture-only account data shared by read projections after confirmed mutations.
///
/// This value owns no persistence, transport, credentials, or production dependencies.
/// The caller must establish confirmation before publishing; an uncertain submission
/// or response-loss receipt must not enter this API. SRS stages and availability dates
/// are supplied by the caller, never inferred. Local publication is not a full sync.
public struct HermeticFixtureAccountProjection: Codable, Equatable, Sendable {
    public let currentLevel: Int
    public private(set) var subjects: [SubjectSnapshot]
    public private(set) var assignments: [AssignmentSnapshot]
    public private(set) var reviews: [ReviewData]
    public let lastFullSyncDate: Date?

    // Review history alone is not proof of which assignment response was applied.
    private struct AppliedReviewReceipt: Codable, Equatable, Sendable {
        let review: ReviewData
        let assignment: AssignmentSnapshot
    }

    private var appliedReviewReceipts: [AppliedReviewReceipt]

    /// Checks seed identity coverage and derives catalog states for assigned subjects.
    /// Browser-only subjects retain their explicitly supplied catalog state.
    /// Historical review stages need not match the assignment's current stage.
    public init(
        currentLevel: Int,
        subjects: [SubjectSnapshot],
        assignments: [AssignmentSnapshot],
        reviews: [ReviewData] = [],
        lastFullSyncDate: Date?
    ) throws {
        var subjectsByID: [Int: SubjectSnapshot] = [:]
        for subject in subjects {
            guard subjectsByID.updateValue(subject, forKey: subject.id) == nil else {
                throw HermeticFixtureAccountProjectionError.duplicateSubjectID(subject.id)
            }
        }
        var assignmentsByID: [Int: AssignmentSnapshot] = [:]
        var assignmentsBySubjectID: [Int: AssignmentSnapshot] = [:]
        for assignment in assignments {
            guard assignmentsByID.updateValue(assignment, forKey: assignment.id) == nil else {
                throw HermeticFixtureAccountProjectionError.duplicateAssignmentID(assignment.id)
            }
            guard assignmentsBySubjectID.updateValue(
                assignment, forKey: assignment.subjectID
            ) == nil else {
                throw HermeticFixtureAccountProjectionError.duplicateAssignmentSubjectID(
                    assignment.subjectID
                )
            }
            guard let subject = subjectsByID[assignment.subjectID],
                  subject.object == assignment.subjectType.rawValue else {
                throw HermeticFixtureAccountProjectionError.assignmentSubjectMismatch(assignment.id)
            }
        }
        var uniqueReviews: [ReviewData] = []
        for review in reviews {
            guard let assignment = assignmentsByID[review.assignmentID],
                  assignment.subjectID == review.subjectID else {
                throw HermeticFixtureAccountProjectionError.reviewAssignmentMismatch(review.assignmentID)
            }
            if let existing = uniqueReviews.first(where: { Self.sameEvent($0, review) }) {
                guard existing == review else {
                    throw HermeticFixtureAccountProjectionError.conflictingReview(review.assignmentID)
                }
            } else {
                uniqueReviews.append(review)
            }
        }
        self.currentLevel = currentLevel
        self.subjects = subjects.map { subject in
            guard let assignment = assignmentsBySubjectID[subject.id] else { return subject }
            var projected = subject
            projected.catalogState = SubjectCatalogState(assignment: assignment)
            return projected
        }
        self.assignments = assignments
        self.reviews = uniqueReviews
        self.lastFullSyncDate = lastFullSyncDate
        appliedReviewReceipts = []
    }

    /// Publishes one caller-confirmed assignment without changing any other cohort.
    ///
    /// Exact review-receipt replay is a no-op, including after newer publications.
    /// A changed response under the same assignment-ID/created-at event is rejected.
    /// Historical seed events without an applied receipt cannot authorize replay.
    /// The caller owns ordering and idempotency for assignment-only lesson updates.
    public mutating func publishConfirmedAssignment(
        _ assignment: AssignmentSnapshot,
        acceptedReview: ReviewData? = nil
    ) throws {
        let assignmentIndex = try validatedAssignmentIndex(assignment)
        if let acceptedReview {
            try Self.validate(acceptedReview, against: assignment)
            if let receipt = appliedReviewReceipts.first(where: {
                Self.sameEvent($0.review, acceptedReview)
            }) {
                guard receipt.review == acceptedReview, receipt.assignment == assignment else {
                    throw HermeticFixtureAccountProjectionError.conflictingReview(assignment.id)
                }
                return
            }
            if let existing = reviews.first(where: { Self.sameEvent($0, acceptedReview) }) {
                guard existing == acceptedReview else {
                    throw HermeticFixtureAccountProjectionError.conflictingReview(assignment.id)
                }
                throw HermeticFixtureAccountProjectionError.missingAppliedReceipt(assignment.id)
            }
        }
        guard let subjectIndex = subjects.firstIndex(where: { $0.id == assignment.subjectID }) else {
            throw HermeticFixtureAccountProjectionError.assignmentSubjectMismatch(assignment.id)
        }

        // All validation precedes publication so throwing leaves the value unchanged.
        assignments[assignmentIndex] = assignment
        subjects[subjectIndex].catalogState = SubjectCatalogState(assignment: assignment)
        if let acceptedReview {
            reviews.append(acceptedReview)
            appliedReviewReceipts.append(AppliedReviewReceipt(
                review: acceptedReview, assignment: assignment
            ))
        }
    }

    private func validatedAssignmentIndex(_ assignment: AssignmentSnapshot) throws -> Int {
        guard let index = assignments.firstIndex(where: { $0.id == assignment.id }) else {
            throw HermeticFixtureAccountProjectionError.unknownAssignment(assignment.id)
        }
        let existing = assignments[index]
        guard existing.subjectID == assignment.subjectID,
              existing.subjectType == assignment.subjectType else {
            throw HermeticFixtureAccountProjectionError.assignmentIdentityMismatch(assignment.id)
        }
        return index
    }

    private static func sameEvent(_ lhs: ReviewData, _ rhs: ReviewData) -> Bool {
        lhs.assignmentID == rhs.assignmentID && lhs.createdAt == rhs.createdAt
    }

    private static func validate(_ review: ReviewData, against assignment: AssignmentSnapshot) throws {
        guard review.assignmentID == assignment.id, review.subjectID == assignment.subjectID else {
            throw HermeticFixtureAccountProjectionError.reviewAssignmentMismatch(review.assignmentID)
        }
        guard review.endingSRSStage == assignment.srsStage else {
            throw HermeticFixtureAccountProjectionError.reviewEndingStageMismatch(review.assignmentID)
        }
    }

    private enum CodingKeys: String, CodingKey {
        case currentLevel, subjects, assignments, reviews, lastFullSyncDate, appliedReviewReceipts
    }

    /// Restores through the same identity checks rather than bypassing seed validation.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(
            currentLevel: values.decode(Int.self, forKey: .currentLevel),
            subjects: values.decode([SubjectSnapshot].self, forKey: .subjects),
            assignments: values.decode([AssignmentSnapshot].self, forKey: .assignments),
            reviews: values.decode([ReviewData].self, forKey: .reviews),
            lastFullSyncDate: values.decodeIfPresent(Date.self, forKey: .lastFullSyncDate)
        )
        let receipts = try values.decode([AppliedReviewReceipt].self, forKey: .appliedReviewReceipts)
        for receipt in receipts {
            _ = try validatedAssignmentIndex(receipt.assignment)
            try Self.validate(receipt.review, against: receipt.assignment)
            guard reviews.contains(receipt.review) else {
                throw HermeticFixtureAccountProjectionError.missingAppliedReceipt(receipt.assignment.id)
            }
            if let existing = appliedReviewReceipts.first(where: {
                Self.sameEvent($0.review, receipt.review)
            }) {
                guard existing == receipt else {
                    throw HermeticFixtureAccountProjectionError.conflictingReview(receipt.assignment.id)
                }
            } else {
                appliedReviewReceipts.append(receipt)
            }
        }
    }
}
