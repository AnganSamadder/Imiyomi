import Foundation
import Testing
import UserNotifications
@testable import WaniKaniCore

struct StudyReminderPolicyTests {
    private func calendar(_ zone: String = "America/New_York") throws -> Calendar {
        var result = Calendar(identifier: .gregorian)
        result.timeZone = try #require(TimeZone(identifier: zone))
        return result
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0,
                      calendar: Calendar) throws -> Date {
        let components = DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)
        return try #require(calendar.date(from: components))
    }

    @Test
    func thresholdUsesFirstEligibleFutureBucketAndQuietEndUsesKnownCount() throws {
        let calendar = try calendar()
        let now = try date(2026, 1, 15, 20, calendar: calendar)
        let dates = try [date(2026, 1, 15, 23, calendar: calendar),
            date(2026, 1, 16, 6, calendar: calendar), date(2026, 1, 16, 7, calendar: calendar)]
        let input = StudyReminderInput(lessonCount: 3, nextReviewAt: dates[0], reviewCount: 3,
            observedAt: now, reviewAvailability: zip(dates, [3, 8, 12]).map {
                StudyReminderReviewAvailability(date: $0.0, count: $0.1)
            })
        let configuration = StudyReminderConfiguration(lessonMinuteOfDay: 360, quietHoursEnabled: true,
            minimumReviewCount: 5)
        let plan = try StudyReminderPlanning.plan(input: input, configuration: configuration,
            prefix: "test", now: now, calendar: calendar)
        #expect(plan.requests.map(\.date) == [dates[2], dates[2]])
        #expect(plan.requests.map(\.count) == [12, 3])
    }

    @Test
    func emptyPlansExplainDisabledReviewsOrUnmetThreshold() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let input = StudyReminderInput(lessonCount: 0, nextReviewAt: now.addingTimeInterval(3_600),
            reviewCount: 3, observedAt: now)
        let calendar = try calendar("UTC")
        let disabled = try StudyReminderPlanning.plan(input: input,
            configuration: StudyReminderConfiguration(reviewEnabled: false), prefix: "t", now: now, calendar: calendar)
        #expect(disabled.requests.isEmpty)
        #expect(disabled.noPlanReason == .reviewsDisabled)
        let threshold = try StudyReminderPlanning.plan(input: input,
            configuration: StudyReminderConfiguration(minimumReviewCount: 5), prefix: "t", now: now, calendar: calendar)
        #expect(threshold.requests.isEmpty)
        #expect(threshold.noPlanReason == .belowMinimum)
    }

    @Test
    func lessonGapUsesNextValidTimeAndQuietOverlapCoversBothOccurrences() throws {
        let calendar = try calendar()
        let beforeGap = try date(2026, 3, 7, 20, calendar: calendar)
        let lesson = try StudyReminderPlanning.plan(input: StudyReminderInput(lessonCount: 1,
            nextReviewAt: nil, reviewCount: 0, observedAt: beforeGap),
            configuration: StudyReminderConfiguration(lessonMinuteOfDay: 150),
            prefix: "t", now: beforeGap, calendar: calendar)
        let nextValid = try date(2026, 3, 8, 3, calendar: calendar)
        #expect(lesson.requests.first?.date == nextValid)
        let beforeOverlap = try date(2026, 11, 1, 0, calendar: calendar)
        let firstOccurrence = try #require(ISO8601DateFormatter().date(from: "2026-11-01T05:45:00Z"))
        let quietEnd = try #require(ISO8601DateFormatter().date(from: "2026-11-01T06:30:00Z"))
        let review = try StudyReminderPlanning.plan(input: StudyReminderInput(lessonCount: 0,
            nextReviewAt: firstOccurrence, reviewCount: 5, observedAt: beforeOverlap),
            configuration: StudyReminderConfiguration(quietHoursEnabled: true,
                quietStartMinuteOfDay: 0, quietEndMinuteOfDay: 90),
            prefix: "t", now: beforeOverlap, calendar: calendar)
        #expect(review.requests.first?.date == quietEnd)
    }

    @Test
    func quietGapEndsAtNextValidTimeAndExactEndIsOutsideWindow() throws {
        let calendar = try calendar()
        let before = try date(2026, 3, 8, 0, calendar: calendar)
        let inside = try date(2026, 3, 8, 1, 30, calendar: calendar)
        let end = try date(2026, 3, 8, 3, calendar: calendar)
        let configuration = StudyReminderConfiguration(quietHoursEnabled: true,
            quietStartMinuteOfDay: 1_320, quietEndMinuteOfDay: 150)
        let plan = try StudyReminderPlanning.plan(input: StudyReminderInput(lessonCount: 0,
            nextReviewAt: inside, reviewCount: 5, observedAt: before), configuration: configuration,
            prefix: "t", now: before, calendar: calendar)
        #expect(plan.requests.first?.date == end)
        #expect(StudyReminderPlanning.afterQuietHours(end, configuration: configuration, calendar: calendar) == end)
    }

    @Test
    @MainActor
    func notificationTriggerPreservesSecondRepeatedHourAsAnAbsoluteInstant() throws {
        let calendar = try calendar()
        var cursor = Date()
        var repeatedHour: Date?
        for _ in 0..<3 {
            let transition = try #require(calendar.timeZone.nextDaylightSavingTimeTransition(after: cursor))
            if calendar.timeZone.secondsFromGMT(for: transition.addingTimeInterval(1))
                < calendar.timeZone.secondsFromGMT(for: transition.addingTimeInterval(-1)) {
                repeatedHour = transition.addingTimeInterval(1_800)
                break
            }
            cursor = transition.addingTimeInterval(1)
        }
        let secondOccurrence = try #require(repeatedHour)
        #expect(calendar.component(.hour, from: secondOccurrence) == 1)
        #expect(calendar.component(.minute, from: secondOccurrence) == 30)
        let request = StudyReminderRequest(id: "t", kind: .review, date: secondOccurrence, count: 5)
        let notification = SystemStudyReminderCenter.notificationRequest(request, calendar: calendar)
        let trigger = try #require(notification.trigger as? UNCalendarNotificationTrigger)
        #expect(trigger.nextTriggerDate() == secondOccurrence)
    }

    @Test
    func invalidConfigurationCannotSilentlyScheduleDefaults() {
        for configuration in [StudyReminderConfiguration(lessonMinuteOfDay: 1_440),
            StudyReminderConfiguration(quietHoursEnabled: true, quietStartMinuteOfDay: 0, quietEndMinuteOfDay: 0),
            StudyReminderConfiguration(minimumReviewCount: 0)] {
            #expect(throws: StudyReminderConfigurationError.invalidValues) { try configuration.validate() }
        }
    }
}
