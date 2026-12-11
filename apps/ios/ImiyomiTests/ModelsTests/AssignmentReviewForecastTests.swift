import XCTest
@testable import WaniKaniCore

final class AssignmentReviewForecastTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_736_956_800)

    private var utcCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    func test_assignmentForecast_groupsFiveDaysAndTracksApprenticePriority() throws {
        let startOfToday = utcCalendar.startOfDay(for: now)
        let assignments = [
            makeAssignment(id: 1, stage: 1, availableAt: now.addingTimeInterval(-3_600)),
            makeAssignment(id: 2, stage: 5, availableAt: now.addingTimeInterval(-1)),
            makeAssignment(id: 3, stage: 4, availableAt: now.addingTimeInterval(2 * 3_600)),
            makeAssignment(
                id: 4,
                stage: 6,
                availableAt: try XCTUnwrap(utcCalendar.date(byAdding: .day, value: 1, to: startOfToday))
                    .addingTimeInterval(3_600)
            ),
            makeAssignment(
                id: 5,
                stage: 2,
                availableAt: try XCTUnwrap(utcCalendar.date(byAdding: .day, value: 4, to: startOfToday))
                    .addingTimeInterval(3_600)
            ),
            makeAssignment(id: 6, stage: 3, availableAt: now, hidden: true),
            makeAssignment(id: 7, stage: 9, availableAt: now),
            makeAssignment(id: 8, stage: 0, availableAt: now, startedAt: nil),
            makeAssignment(
                id: 9,
                stage: 3,
                availableAt: try XCTUnwrap(utcCalendar.date(byAdding: .day, value: 5, to: startOfToday))
            )
        ]

        let forecast = AssignmentReviewForecast(
            assignments: assignments,
            now: now,
            calendar: utcCalendar
        )

        XCTAssertEqual(forecast.availableNowCount, 2)
        XCTAssertEqual(forecast.apprenticeAvailableNowCount, 1)
        XCTAssertEqual(forecast.dailyReviews.count, 5)
        XCTAssertEqual(
            forecast.dailyReviews.map(\.incomingCount),
            [1, 1, 0, 0, 1]
        )
        XCTAssertEqual(
            forecast.dailyReviews.map(\.cumulativeCount),
            [3, 4, 4, 4, 5]
        )
        XCTAssertEqual(
            forecast.dailyReviews.map(\.apprenticeIncomingCount),
            [1, 0, 0, 0, 1]
        )
        XCTAssertEqual(
            forecast.dailyReviews.map(\.apprenticeCumulativeCount),
            [2, 2, 2, 2, 3]
        )
    }

    private func makeAssignment(
        id: Int,
        stage: Int,
        availableAt: Date?,
        hidden: Bool = false,
        startedAt: Date? = Date(timeIntervalSince1970: 1_700_000_000)
    ) -> AssignmentSnapshot {
        AssignmentSnapshot(
            id: id,
            subjectID: id,
            subjectType: .kanji,
            srsStage: stage,
            availableAt: availableAt,
            unlockedAt: Date(timeIntervalSince1970: 1_699_000_000),
            startedAt: startedAt,
            passedAt: nil,
            burnedAt: stage == 9 ? Date(timeIntervalSince1970: 1_710_000_000) : nil,
            hidden: hidden
        )
    }
}
