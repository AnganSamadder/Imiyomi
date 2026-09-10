import Foundation
import UserNotifications

public protocol NotificationCenterProtocol {
    func requestAuthorization(options: UNAuthorizationOptions) async throws -> Bool
    func getAuthorizationStatus() async -> UNAuthorizationStatus
    func add(_ request: UNNotificationRequest) async throws
    func removeAllPendingNotificationRequests()
    func removePendingNotificationRequests(withIdentifiers identifiers: [String])
    func pendingNotificationRequests() async -> [UNNotificationRequest]
}

extension UNUserNotificationCenter: NotificationCenterProtocol {
    public func getAuthorizationStatus() async -> UNAuthorizationStatus {
        await notificationSettings().authorizationStatus
    }
}

public final class NotificationManager {
    private let center: NotificationCenterProtocol
    private let calendar: Calendar
    private let now: @Sendable () -> Date

    public init(
        center: NotificationCenterProtocol? = nil,
        calendar: Calendar = .current,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.notificationManager)
        self.center = center ?? UNUserNotificationCenter.current()
        self.calendar = calendar
        self.now = now
    }

    // MARK: - Authorization

    public func requestAuthorization() async throws -> Bool {
        try await center.requestAuthorization(options: [.alert, .badge, .sound])
    }

    public func getAuthorizationStatus() async -> UNAuthorizationStatus {
        await center.getAuthorizationStatus()
    }

    // MARK: - Scheduling

    public func scheduleReviewReminder(at date: Date, reviewCount: Int) async throws {
        let content = UNMutableNotificationContent()
        content.title = "Reviews Available"
        content.body = reviewCount == 1
            ? "You have 1 review waiting!"
            : "You have \(reviewCount) reviews waiting!"
        content.sound = .default
        content.badge = NSNumber(value: reviewCount)

        let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)

        let request = UNNotificationRequest(
            identifier: "review-reminder-\(date.timeIntervalSince1970)",
            content: content,
            trigger: trigger
        )

        try await center.add(request)
    }

    public func scheduleLessonReminder(lessonCount: Int) async throws {
        let content = UNMutableNotificationContent()
        content.title = "Lessons Available"
        content.body = lessonCount == 1
            ? "You have 1 lesson available!"
            : "You have \(lessonCount) lessons available!"
        content.sound = .default

        let tomorrowAt9AM = try nextDayDateComponents(hour: 9, minute: 0)
        let trigger = UNCalendarNotificationTrigger(dateMatching: tomorrowAt9AM, repeats: false)

        let request = UNNotificationRequest(
            identifier: "lesson-reminder",
            content: content,
            trigger: trigger
        )

        try await center.add(request)
    }

    private func nextDayDateComponents(hour: Int, minute: Int) throws -> DateComponents {
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: now()) else {
            throw NotificationSchedulingError.invalidNextDay
        }
        var components = calendar.dateComponents([.year, .month, .day], from: tomorrow)
        components.calendar = calendar
        components.timeZone = calendar.timeZone
        components.hour = hour
        components.minute = minute
        return components
    }

    // MARK: - Management

    public func cancelAllNotifications() {
        center.removeAllPendingNotificationRequests()
    }

    public func cancelNotification(withIdentifier identifier: String) {
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
    }

    public func getPendingNotifications() async -> [UNNotificationRequest] {
        await center.pendingNotificationRequests()
    }

    public func updateBadgeCount(_ count: Int) {
        let content = UNMutableNotificationContent()
        content.badge = NSNumber(value: count)
    }
}

private enum NotificationSchedulingError: Error {
    case invalidNextDay
}
