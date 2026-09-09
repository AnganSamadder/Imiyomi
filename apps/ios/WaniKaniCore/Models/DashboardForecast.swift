import Foundation

/// Reviews becoming available at one API-provided hourly boundary.
public struct HourlyReviewForecast: Equatable, Sendable {
    public let availableAt: Date
    public let incomingCount: Int
    public let cumulativeCount: Int

    public init(availableAt: Date, incomingCount: Int, cumulativeCount: Int) {
        self.availableAt = availableAt
        self.incomingCount = incomingCount
        self.cumulativeCount = cumulativeCount
    }
}

/// The actionable queues and review workload derivable from API summary data.
public struct DashboardForecast: Equatable, Sendable {
    public let availableLessonsCount: Int
    public let availableReviewsCount: Int
    public let hourlyReviews: [HourlyReviewForecast]
    public let reviewWorkloadAtHorizon: Int
    public let nextReviewsAt: Date?

    /// Builds a deterministic forecast covering now through the next 24 hours.
    public init(summary: SummaryData, now: Date) {
        let horizon = now.addingTimeInterval(24 * 60 * 60)

        availableLessonsCount = summary.lessons
            .filter { $0.availableAt <= now }
            .reduce(0) { $0 + $1.subjectIDs.count }
        availableReviewsCount = summary.reviews
            .filter { $0.availableAt <= now }
            .reduce(0) { $0 + $1.subjectIDs.count }

        let incomingByDate = summary.reviews
            .filter { $0.availableAt > now && $0.availableAt <= horizon }
            .reduce(into: [Date: Int]()) { counts, review in
                counts[review.availableAt, default: 0] += review.subjectIDs.count
            }

        var cumulativeCount = availableReviewsCount
        hourlyReviews = incomingByDate
            .sorted { $0.key < $1.key }
            .map { availableAt, incomingCount in
                cumulativeCount += incomingCount
                return HourlyReviewForecast(
                    availableAt: availableAt,
                    incomingCount: incomingCount,
                    cumulativeCount: cumulativeCount
                )
            }
        reviewWorkloadAtHorizon = cumulativeCount
        nextReviewsAt = summary.nextReviewsAt
    }
}
