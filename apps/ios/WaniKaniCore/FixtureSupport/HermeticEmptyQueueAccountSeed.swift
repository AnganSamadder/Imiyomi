import Foundation

/// Builds a synthetic returning-account seed with no work due at a fixed study time.
/// This is initial fixture construction, never a migration or a scheduling policy.
public enum HermeticEmptyQueueAccountSeed {
    /// Root admission must persist this separately from the study-clock schema version.
    // Revision 2 consumes initial active values with permanent Guru credit.
    // Revision 1 stored accounts must be preserved, not retroactively repaired.
    public static let revision = 2

    /// An explicit declaration of initial fixture values, validated before transformation.
    ///
    /// Deliberately not Codable and not initialized from a restored account projection.
    /// Root must supply freshly constructed canonical active seed values, before any
    /// admission, publication or restoration. This value cannot establish provenance
    /// itself; callers must never extract these arguments from a persisted account.
    public struct InitialActiveSeed: Sendable {
        fileprivate let account: HermeticFixtureAccountProjection

        /// Validates the declared initial catalog, assignments and linked history.
        public init(
            declaredInitialCurrentLevel: Int,
            subjects: [SubjectSnapshot],
            assignments: [AssignmentSnapshot],
            reviews: [ReviewData],
            lastFullSyncDate: Date?
        ) throws {
            account = try HermeticFixtureAccountProjection(
                currentLevel: declaredInitialCurrentLevel, subjects: subjects,
                assignments: assignments, reviews: reviews, lastFullSyncDate: lastFullSyncDate
            )
        }
    }

    /// Retains started assignments and history, deferring only eligible due Reviews.
    ///
    /// The two-hour offset is an explicit synthetic seed choice, not a server result.
    /// Already-future and unknown dates remain unchanged. Unstarted assignments are
    /// omitted and their catalog subjects become locked, not completed Lessons.
    /// The result must be admitted only under a matching fresh seed revision/profile.
    public static func make(
        fromInitial initial: InitialActiveSeed,
        studyDate: Date
    ) throws -> HermeticFixtureAccountProjection {
        let account = initial.account
        let syntheticAvailability = studyDate.addingTimeInterval(2 * 60 * 60)
        let assignments = account.assignments.filter { $0.startedAt != nil }.map { assignment in
            guard !assignment.hidden, assignment.burnedAt == nil,
                  (1...8).contains(assignment.srsStage),
                  let availableAt = assignment.availableAt, availableAt <= studyDate else {
                return assignment
            }
            return AssignmentSnapshot(
                id: assignment.id, subjectID: assignment.subjectID,
                subjectType: assignment.subjectType, srsStage: assignment.srsStage,
                availableAt: syntheticAvailability, unlockedAt: assignment.unlockedAt,
                startedAt: assignment.startedAt, passedAt: assignment.passedAt,
                burnedAt: assignment.burnedAt, hidden: assignment.hidden
            )
        }
        let assignedSubjectIDs = Set(assignments.map(\.subjectID))
        let subjects = account.subjects.map { subject in
            guard !assignedSubjectIDs.contains(subject.id) else { return subject }
            var lockedSubject = subject
            lockedSubject.catalogState = .locked
            return lockedSubject
        }
        // Revalidate identity/history after omitting unstarted assignments. A history
        // event referring to an omitted assignment is an error, never discarded data.
        return try HermeticFixtureAccountProjection(
            currentLevel: account.currentLevel, subjects: subjects, assignments: assignments,
            reviews: account.reviews, lastFullSyncDate: account.lastFullSyncDate
        )
    }
}
