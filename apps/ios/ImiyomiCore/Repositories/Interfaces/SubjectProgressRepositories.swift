public protocol SubjectProgressRepositoryProtocol: Sendable {
    func fetchAssignment(subjectID: Int) async throws -> AssignmentSnapshot?
}

/// Loads the read-only review statistics associated with a subject.
public protocol SubjectStatisticsRepositoryProtocol: Sendable {
    func fetchReviewStatistic(subjectID: Int) async throws -> ReviewStatisticData?
}

/// A statistics repository that intentionally returns no data.
public struct EmptySubjectStatisticsRepository: SubjectStatisticsRepositoryProtocol {
    /// Creates an empty statistics repository.
    public init() {}

    /// Returns no review statistic for every subject.
    public func fetchReviewStatistic(subjectID _: Int) async throws -> ReviewStatisticData? {
        nil
    }
}
