import Foundation

public struct StudyReminderConfiguration: Codable, Equatable, Hashable, Sendable {
    public static let defaults = StudyReminderConfiguration()
    public let lessonMinuteOfDay: Int
    public let reviewEnabled: Bool
    public let quietHoursEnabled: Bool
    public let quietStartMinuteOfDay: Int
    public let quietEndMinuteOfDay: Int
    public let minimumReviewCount: Int?

    public init(lessonMinuteOfDay: Int = 540, reviewEnabled: Bool = true, quietHoursEnabled: Bool = false,
                quietStartMinuteOfDay: Int = 1_320, quietEndMinuteOfDay: Int = 420,
                minimumReviewCount: Int? = nil) {
        self.lessonMinuteOfDay = lessonMinuteOfDay
        self.reviewEnabled = reviewEnabled
        self.quietHoursEnabled = quietHoursEnabled
        self.quietStartMinuteOfDay = quietStartMinuteOfDay
        self.quietEndMinuteOfDay = quietEndMinuteOfDay
        self.minimumReviewCount = minimumReviewCount
    }

    public func validate() throws {
        guard (0..<1_440).contains(lessonMinuteOfDay), (0..<1_440).contains(quietStartMinuteOfDay),
              (0..<1_440).contains(quietEndMinuteOfDay),
              !quietHoursEnabled || quietStartMinuteOfDay != quietEndMinuteOfDay,
              minimumReviewCount.map({ (1...10_000).contains($0) }) ?? true else {
            throw StudyReminderConfigurationError.invalidValues
        }
    }
}

public enum StudyReminderConfigurationError: Error, Equatable, Sendable { case invalidValues }

public struct StudyReminderPreferences: Equatable, Sendable {
    public let enabled: Bool
    public let configuration: StudyReminderConfiguration

    public init(enabled: Bool, configuration: StudyReminderConfiguration = .defaults) {
        self.enabled = enabled
        self.configuration = configuration
    }
}

public struct StudyReminderReviewAvailability: Equatable, Sendable {
    public let date: Date
    public let count: Int
    public init(date: Date, count: Int) { self.date = date; self.count = count }
}

public enum StudyReminderNoPlanReason: Equatable, Sendable {
    case noFutureWork, reviewsDisabled, belowMinimum, accessExpiresBeforePlan
}

public struct StudyReminderPlan: Equatable, Sendable {
    public let requests: [StudyReminderRequest]
    public let noPlanReason: StudyReminderNoPlanReason?
}

extension StudyReminderPlanning {
    public static func plan(input: StudyReminderInput, configuration: StudyReminderConfiguration,
                            prefix: String, now: Date, calendar: Calendar,
                            retainedLessonDate: Date? = nil) throws -> StudyReminderPlan {
        try configuration.validate()
        var requests: [StudyReminderRequest] = []
        let reviews = input.reviewAvailability.filter { $0.date > now && $0.count > 0 }.sorted { $0.date < $1.date }
        if configuration.reviewEnabled,
           let candidate = reviews.first(where: { $0.count >= (configuration.minimumReviewCount ?? 1) }) {
            let date = afterQuietHours(candidate.date, configuration: configuration, calendar: calendar)
            let count = reviews.last(where: { $0.date <= date })?.count ?? candidate.count
            requests.append(StudyReminderRequest(id: prefix + ".review", kind: .review,
                date: Date(timeIntervalSince1970: ceil(date.timeIntervalSince1970)), count: count))
        }
        if input.lessonCount > 0,
           let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)),
           let next = localTime(configuration.lessonMinuteOfDay, on: tomorrow, calendar: calendar, repeated: .first) {
            let fresh = afterQuietHours(next, configuration: configuration, calendar: calendar)
            let retained = retainedLessonDate.flatMap { $0 > now ? $0 : nil }
            let date = retained ?? fresh
            requests.append(StudyReminderRequest(id: prefix + ".lesson", kind: .lesson,
                date: date, count: input.lessonCount))
        }
        let reason: StudyReminderNoPlanReason?
        if !requests.isEmpty { reason = nil } else if !configuration.reviewEnabled && !reviews.isEmpty {
            reason = .reviewsDisabled
        } else if !reviews.isEmpty { reason = .belowMinimum } else { reason = .noFutureWork }
        return StudyReminderPlan(requests: requests, noPlanReason: reason)
    }

    /// Date intervals cover repeated wall-clock minutes and overnight windows.
    static func afterQuietHours(_ date: Date, configuration: StudyReminderConfiguration,
                                calendar: Calendar) -> Date {
        guard configuration.quietHoursEnabled else { return date }
        let day = calendar.startOfDay(for: date)
        for offset in [-1, 0] {
            guard let startDay = calendar.date(byAdding: .day, value: offset, to: day),
                  let start = localTime(configuration.quietStartMinuteOfDay, on: startDay,
                    calendar: calendar, repeated: .first),
                  let endDay = calendar.date(byAdding: .day,
                    value: configuration.quietStartMinuteOfDay > configuration.quietEndMinuteOfDay ? 1 : 0,
                    to: startDay),
                  let end = localTime(configuration.quietEndMinuteOfDay, on: endDay,
                    calendar: calendar, repeated: .last) else { continue }
            if start <= date && date < end { return end }
        }
        return date
    }

    private static func localTime(_ minute: Int, on day: Date, calendar: Calendar,
                                  repeated: Calendar.RepeatedTimePolicy) -> Date? {
        calendar.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: day,
            matchingPolicy: .nextTime, repeatedTimePolicy: repeated, direction: .forward)
    }
}
