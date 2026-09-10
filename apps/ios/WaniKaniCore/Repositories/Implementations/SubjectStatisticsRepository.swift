/// Loads one subject's review statistics from the official API.
@MainActor
public final class SubjectStatisticsRepository: SubjectStatisticsRepositoryProtocol {
    private let api: WaniKaniAPI

    /// Creates a subject statistics repository backed by the provided API client.
    public init(api: WaniKaniAPI) {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.subjectStatisticsRepository)
        self.api = api
    }

    /// Returns the visible review statistic for the subject, when one exists.
    public func fetchReviewStatistic(subjectID: Int) async throws -> ReviewStatisticData? {
        try await api.getReviewStatistics(subjectIDs: [subjectID])
            .first { !$0.data.hidden }
            .map(\.data)
    }
}
