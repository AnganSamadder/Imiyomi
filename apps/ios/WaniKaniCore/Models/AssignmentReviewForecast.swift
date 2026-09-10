import Foundation

/// Assignment-backed reviews becoming available during one calendar day.
public struct DailyReviewForecast: Equatable, Sendable, Identifiable {
    public let day: Date
    public let incomingCount: Int
    public let apprenticeIncomingCount: Int
    public let cumulativeCount: Int
    public let apprenticeCumulativeCount: Int

    public var id: Date { day }

    public init(
        day: Date,
        incomingCount: Int,
        apprenticeIncomingCount: Int,
        cumulativeCount: Int,
        apprenticeCumulativeCount: Int
    ) {
        self.day = day
        self.incomingCount = incomingCount
        self.apprenticeIncomingCount = apprenticeIncomingCount
        self.cumulativeCount = cumulativeCount
        self.apprenticeCumulativeCount = apprenticeCumulativeCount
    }
}

/// Five-day review workload derived from the synced assignment cache.
public struct AssignmentReviewForecast: Equatable, Sendable {
    public let availableNowCount: Int
    public let apprenticeAvailableNowCount: Int
    public let dailyReviews: [DailyReviewForecast]

    public init(
        assignments: [AssignmentSnapshot],
        now: Date,
        calendar: Calendar = .current
    ) {
        let activeReviews = assignments.filter { assignment in
            !assignment.hidden &&
                assignment.startedAt != nil &&
                assignment.burnedAt == nil &&
                (1...8).contains(assignment.srsStage) &&
                assignment.availableAt != nil
        }
        let availableNow = activeReviews.filter { ($0.availableAt ?? .distantFuture) <= now }
        availableNowCount = availableNow.count
        apprenticeAvailableNowCount = availableNow.count { (1...4).contains($0.srsStage) }

        let startOfToday = calendar.startOfDay(for: now)
        var incomingCounts = Array(repeating: 0, count: 5)
        var apprenticeIncomingCounts = Array(repeating: 0, count: 5)

        for assignment in activeReviews {
            guard let availableAt = assignment.availableAt, availableAt > now else { continue }
            let availableDay = calendar.startOfDay(for: availableAt)
            guard let dayOffset = calendar.dateComponents(
                [.day],
                from: startOfToday,
                to: availableDay
            ).day,
                (0..<5).contains(dayOffset) else {
                continue
            }

            incomingCounts[dayOffset] += 1
            if (1...4).contains(assignment.srsStage) {
                apprenticeIncomingCounts[dayOffset] += 1
            }
        }

        var cumulativeCount = availableNowCount
        var apprenticeCumulativeCount = apprenticeAvailableNowCount
        dailyReviews = (0..<5).compactMap { dayOffset in
            guard let day = calendar.date(byAdding: .day, value: dayOffset, to: startOfToday) else {
                return nil
            }
            cumulativeCount += incomingCounts[dayOffset]
            apprenticeCumulativeCount += apprenticeIncomingCounts[dayOffset]
            return DailyReviewForecast(
                day: day,
                incomingCount: incomingCounts[dayOffset],
                apprenticeIncomingCount: apprenticeIncomingCounts[dayOffset],
                cumulativeCount: cumulativeCount,
                apprenticeCumulativeCount: apprenticeCumulativeCount
            )
        }
    }
}
