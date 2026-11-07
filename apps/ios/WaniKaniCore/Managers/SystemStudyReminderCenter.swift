import Foundation
import UserNotifications

@MainActor
public final class SystemStudyReminderCenter: StudyReminderCenter {
    private let center: UNUserNotificationCenter

    public init() {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.notificationManager)
        center = .current()
    }

    public func permission() async -> StudyReminderPermission {
        switch await center.notificationSettings().authorizationStatus {
        case .authorized, .provisional, .ephemeral: return .allowed
        case .notDetermined: return .notRequested
        default: return .denied
        }
    }

    public func add(_ request: StudyReminderRequest, calendar: Calendar) async throws {
        try await center.add(Self.notificationRequest(request, calendar: calendar))
    }

    public static func notificationRequest(_ request: StudyReminderRequest,
                                           calendar _: Calendar) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = request.kind == .review ? "Review reminder" : "Lesson reminder"
        content.body = request.kind == .review
            ? "At the last refresh, at least \(request.count) reviews were expected by this time. "
                + "Open the app for current availability."
            : "At the last refresh, \(request.count) lessons were available. "
                + "Open the app to check your current lessons."
        content.sound = .default
        // A forecast cannot establish the current SRS app-icon count.
        content.badge = nil
        content.userInfo = ["wkStudyReminderVersion": 1, "kind": request.kind.rawValue,
                            "plannedAt": request.date.timeIntervalSince1970, "count": request.count]
        // Local components lose the distinction between first and last repeated hours.
        // Planning uses the user's calendar; transport preserves its absolute instant.
        var transportCalendar = Calendar(identifier: .gregorian)
        transportCalendar.timeZone = .gmt
        var components = transportCalendar.dateComponents([.year, .month, .day, .hour, .minute, .second],
            from: request.date)
        components.calendar = transportCalendar
        components.timeZone = .gmt
        return UNNotificationRequest(identifier: request.id, content: content,
            trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false))
    }

    public func pendingIdentifiers() async -> [String] { await center.pendingNotificationRequests().map(\.identifier) }
    public func deliveredIdentifiers() async -> [String] {
        await center.deliveredNotifications().map { $0.request.identifier }
    }
    public func removePending(_ identifiers: [String]) {
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
    }
    public func removeDelivered(_ identifiers: [String]) {
        center.removeDeliveredNotifications(withIdentifiers: identifiers)
    }
    public func clearBadge() async throws { try await center.setBadgeCount(0) }
}
