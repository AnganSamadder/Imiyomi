import Foundation

/// Deterministic long-history activity used to exercise Progress calendar states.
public struct FixtureProgressActivityProfile: Sendable {
    public let calendar: Calendar
    public let startDate: Date
    public let referenceDate: Date
    public let explicitEmptyMonth: Date
    public let denseMonth: Date

    public var historyDayCount: Int {
        (calendar.dateComponents([.day], from: startDate, to: referenceDate).day ?? 0) + 1
    }

    /// A fixed profile spanning 2024–2026 in a DST-observing time zone.
    public static let longHistory: FixtureProgressActivityProfile = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US_POSIX")
        guard let timeZone = TimeZone(identifier: "America/New_York") else {
            preconditionFailure("The system time-zone database is missing America/New_York.")
        }
        calendar.timeZone = timeZone
        calendar.firstWeekday = 1
        calendar.minimumDaysInFirstWeek = 1

        func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 0) -> Date {
            guard let value = calendar.date(from: DateComponents(
                timeZone: calendar.timeZone,
                year: year,
                month: month,
                day: day,
                hour: hour
            )) else {
                preconditionFailure("Invalid fixed fixture date \(year)-\(month)-\(day).")
            }
            return value
        }

        return FixtureProgressActivityProfile(
            calendar: calendar,
            startDate: date(2024, 1, 1),
            referenceDate: date(2026, 8, 20),
            explicitEmptyMonth: date(2025, 2, 1),
            denseMonth: date(2025, 1, 1)
        )
    }()

    public init(
        calendar: Calendar,
        startDate: Date,
        referenceDate: Date,
        explicitEmptyMonth: Date,
        denseMonth: Date
    ) {
        self.calendar = calendar
        self.startDate = calendar.startOfDay(for: startDate)
        self.referenceDate = calendar.startOfDay(for: referenceDate)
        self.explicitEmptyMonth = calendar.startOfDay(for: explicitEmptyMonth)
        self.denseMonth = calendar.startOfDay(for: denseMonth)
    }

    /// Generates stable review records without reading an account or transport.
    public func reviews(subjectIDs: [Int]) -> [ReviewData] {
        let stableSubjectIDs = subjectIDs.isEmpty ? [1] : subjectIDs
        var result: [ReviewData] = []
        var reviewID = 0

        for day in days(from: startDate, through: referenceDate) {
            let count = reviewCount(on: day)
            guard count > 0 else { continue }
            let noon = calendar.date(bySettingHour: 12, minute: 0, second: 0, of: day) ?? day
            for index in 0..<count {
                let createdAt = calendar.date(byAdding: .second, value: index * 37, to: noon) ?? noon
                result.append(ReviewData(
                    createdAt: createdAt,
                    assignmentID: 700_000 + reviewID,
                    subjectID: stableSubjectIDs[reviewID % stableSubjectIDs.count],
                    spacedRepetitionSystemID: 1,
                    startingSRSStage: 2 + (reviewID % 5),
                    endingSRSStage: 3 + (reviewID % 5),
                    incorrectMeaningAnswers: reviewID % 11 == 0 ? 1 : 0,
                    incorrectReadingAnswers: reviewID % 23 == 0 ? 1 : 0
                ))
                reviewID += 1
            }
        }
        return result
    }

    /// Stable lesson-start dates distributed across the full history.
    public func lessonStartDates(count: Int) -> [Date] {
        guard count > 0, historyDayCount > 0 else { return [] }
        let eligibleDays = days(from: startDate, through: referenceDate).filter { day in
            !calendar.isDate(day, equalTo: explicitEmptyMonth, toGranularity: .month)
        }
        guard !eligibleDays.isEmpty else { return [] }
        return (0..<count).compactMap { index in
            let eligibleIndex = min(
                (index * max(eligibleDays.count - 1, 1)) / max(count - 1, 1),
                eligibleDays.count - 1
            )
            let day = eligibleDays[eligibleIndex]
            return calendar.date(bySettingHour: 9, minute: 15, second: 0, of: day)
        }
    }

    /// Deterministic intensity for one calendar day.
    public func reviewCount(on date: Date) -> Int {
        let day = calendar.startOfDay(for: date)
        guard day >= startDate, day <= referenceDate else { return 0 }
        if calendar.isDate(day, equalTo: explicitEmptyMonth, toGranularity: .month) {
            return 0
        }
        if calendar.isDate(day, equalTo: denseMonth, toGranularity: .month) {
            return 64 + (calendar.component(.day, from: day) * 2)
        }

        let components = calendar.dateComponents([.year, .month, .day], from: day)
        if components.year == 2024, components.month == 2, components.day == 29 {
            return 88
        }
        if components.year == 2025, components.month == 11, components.day == 2 {
            return 72
        }
        if components.year == 2026, components.month == 3, components.day == 8 {
            return 72
        }

        let ordinal = calendar.dateComponents([.day], from: startDate, to: day).day ?? 0
        if ordinal % 29 == 0 { return 48 }
        if ordinal % 7 == 0 { return 0 }
        return 2 + (ordinal % 13)
    }

    public func days(inMonthContaining date: Date) -> [Date] {
        guard let interval = calendar.dateInterval(of: .month, for: date) else { return [] }
        let last = calendar.date(byAdding: .day, value: -1, to: interval.end) ?? interval.start
        return days(from: interval.start, through: last)
    }

    private func days(from start: Date, through end: Date) -> [Date] {
        var result: [Date] = []
        var cursor = calendar.startOfDay(for: start)
        let final = calendar.startOfDay(for: end)
        while cursor <= final {
            result.append(cursor)
            guard let next = calendar.date(byAdding: .day, value: 1, to: cursor),
                  next > cursor else {
                break
            }
            cursor = next
        }
        return result
    }
}
