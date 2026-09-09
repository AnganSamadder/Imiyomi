import XCTest
@testable import WaniKaniCore

final class DashboardForecastTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_736_956_800)

    func test_init_whenReviewsCrossForecastBoundaries_separatesDueAndFutureReviews() {
        let summary = SummaryData(
            lessons: [
                LessonSummary(availableAt: now, subjectIDs: [1, 2]),
                LessonSummary(availableAt: now.addingTimeInterval(1), subjectIDs: [3])
            ],
            reviews: [
                ReviewSummary(availableAt: now, subjectIDs: [10, 11]),
                ReviewSummary(availableAt: now.addingTimeInterval(3_600), subjectIDs: [12, 13, 14]),
                ReviewSummary(availableAt: now.addingTimeInterval(24 * 3_600), subjectIDs: [15]),
                ReviewSummary(availableAt: now.addingTimeInterval((24 * 3_600) + 1), subjectIDs: [16, 17])
            ],
            nextReviewsAt: now.addingTimeInterval(3_600)
        )

        let forecast = DashboardForecast(summary: summary, now: now)

        XCTAssertEqual(forecast.availableLessonsCount, 2)
        XCTAssertEqual(forecast.availableReviewsCount, 2)
        XCTAssertEqual(
            forecast.hourlyReviews,
            [
                HourlyReviewForecast(
                    availableAt: now.addingTimeInterval(3_600),
                    incomingCount: 3,
                    cumulativeCount: 5
                ),
                HourlyReviewForecast(
                    availableAt: now.addingTimeInterval(24 * 3_600),
                    incomingCount: 1,
                    cumulativeCount: 6
                )
            ]
        )
        XCTAssertEqual(forecast.reviewWorkloadAtHorizon, 6)
    }

    func test_init_whenReviewSummariesShareAnHour_combinesCountsAndAccumulatesWorkload() {
        let firstHour = now.addingTimeInterval(3_600)
        let laterHour = now.addingTimeInterval(3 * 3_600)
        let summary = SummaryData(
            lessons: [],
            reviews: [
                ReviewSummary(availableAt: now.addingTimeInterval(-1), subjectIDs: Array(1...12)),
                ReviewSummary(availableAt: firstHour, subjectIDs: [20, 21, 22]),
                ReviewSummary(availableAt: firstHour, subjectIDs: [23, 24]),
                ReviewSummary(availableAt: laterHour, subjectIDs: [25, 26, 27])
            ],
            nextReviewsAt: firstHour
        )

        let forecast = DashboardForecast(summary: summary, now: now)

        XCTAssertEqual(
            forecast.hourlyReviews,
            [
                HourlyReviewForecast(availableAt: firstHour, incomingCount: 5, cumulativeCount: 17),
                HourlyReviewForecast(availableAt: laterHour, incomingCount: 3, cumulativeCount: 20)
            ]
        )
        XCTAssertEqual(forecast.reviewWorkloadAtHorizon, 20)
    }

    func test_init_whenSummaryIsEmpty_returnsHonestEmptyForecast() {
        let summary = SummaryData(lessons: [], reviews: [], nextReviewsAt: nil)

        let forecast = DashboardForecast(summary: summary, now: now)

        XCTAssertEqual(forecast.availableLessonsCount, 0)
        XCTAssertEqual(forecast.availableReviewsCount, 0)
        XCTAssertEqual(forecast.hourlyReviews, [])
        XCTAssertEqual(forecast.reviewWorkloadAtHorizon, 0)
        XCTAssertNil(forecast.nextReviewsAt)
    }
}
