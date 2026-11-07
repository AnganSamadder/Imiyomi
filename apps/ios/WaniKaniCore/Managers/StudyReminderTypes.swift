import Foundation

public struct StudyReminderAccount: Equatable, Sendable {
    public let scope: String
    public let revision: Int
    public let accessIdentity: String
    public let expiresAt: Date?
    public let canSchedule: Bool

    public init(scope: String, revision: Int, accessIdentity: String, expiresAt: Date? = nil,
                canSchedule: Bool = true) {
        self.scope = scope
        self.revision = revision
        self.accessIdentity = accessIdentity
        self.expiresAt = expiresAt
        self.canSchedule = canSchedule
    }
}

public struct StudyReminderInput: Equatable, Sendable {
    public let lessonCount: Int
    public let nextReviewAt: Date?
    public let reviewCount: Int
    public let observedAt: Date
    public let reviewAvailability: [StudyReminderReviewAvailability]

    public init(lessonCount: Int, nextReviewAt: Date?, reviewCount: Int, observedAt: Date,
                reviewAvailability: [StudyReminderReviewAvailability]? = nil) {
        self.lessonCount = lessonCount
        self.nextReviewAt = nextReviewAt
        self.reviewCount = reviewCount
        self.observedAt = observedAt
        self.reviewAvailability = reviewAvailability
            ?? nextReviewAt.map { [StudyReminderReviewAvailability(date: $0, count: reviewCount)] } ?? []
    }
}

public struct StudyReminderRequest: Equatable, Sendable, Identifiable {
    public enum Kind: String, Codable, Sendable { case review, lesson }
    public let id: String
    public let kind: Kind
    public let date: Date
    public let count: Int

    public init(id: String, kind: Kind, date: Date, count: Int) {
        self.id = id
        self.kind = kind
        self.date = date
        self.count = count
    }
}

public enum StudyReminderPermission: Equatable, Sendable { case allowed, denied, notRequested }

public struct StudyReminderStatus: Equatable, Sendable {
    public enum Phase: Equatable, Sendable { case disabled, waitingForRefresh, permissionDenied, permissionNotRequested,
        scheduling, scheduled, empty, stale, failed }
    public enum Issue: Equatable, Sendable {
        case preferencesUnavailable, schedulingFailed, pendingReadbackFailed, badgeResetFailed
    }
    public let phase: Phase
    public let requests: [StudyReminderRequest]
    public let issue: Issue?
    public let noPlanReason: StudyReminderNoPlanReason?

    public init(_ phase: Phase, requests: [StudyReminderRequest] = [], issue: Issue? = nil,
                noPlanReason: StudyReminderNoPlanReason? = nil) {
        self.phase = phase
        self.requests = requests
        self.issue = issue
        self.noPlanReason = noPlanReason
    }
}

@MainActor
public protocol StudyReminderCenter: AnyObject {
    func permission() async -> StudyReminderPermission
    func add(_ request: StudyReminderRequest, calendar: Calendar) async throws
    func pendingIdentifiers() async -> [String]
    func deliveredIdentifiers() async -> [String]
    func removePending(_ identifiers: [String])
    func removeDelivered(_ identifiers: [String])
    func clearBadge() async throws
}

public enum StudyReminderPlanning {
    public static func requests(input: StudyReminderInput, prefix: String, now: Date,
                                calendar: Calendar) -> [StudyReminderRequest] {
        var result: [StudyReminderRequest] = []
        if let date = input.nextReviewAt, date > now, input.reviewCount > 0 {
            result.append(StudyReminderRequest(id: prefix + ".review", kind: .review,
                date: Date(timeIntervalSince1970: ceil(date.timeIntervalSince1970)), count: input.reviewCount))
        }
        if input.lessonCount > 0,
           let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)),
           let date = calendar.nextDate(after: tomorrow.addingTimeInterval(-1),
               matching: DateComponents(hour: 9, minute: 0, second: 0),
               matchingPolicy: .nextTime, repeatedTimePolicy: .first), date > now {
            result.append(StudyReminderRequest(id: prefix + ".lesson", kind: .lesson,
                date: date, count: input.lessonCount))
        }
        return result
    }

    public static func owns(_ identifier: String) -> Bool {
        identifier.hasPrefix("wanikani.study.v1.") || identifier == "lesson-reminder"
            || identifier.hasPrefix("review-reminder-")
    }
}
