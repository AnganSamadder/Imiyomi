import SwiftUI
import WaniKaniCore

struct StudyReminderStatusView: View {
    let status: StudyReminderStatus
    let retry: () async -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(message).accessibilityIdentifier("settings-reminder-status")
            if status.issue == .badgeResetFailed, status.phase != .failed {
                Text("The old app badge could not be cleared. Retry when notification access is available.")
            }
            ForEach(status.requests) { request in
                Text(requestLabel(request))
            }
            if status.issue != nil || status.phase == .failed || status.phase == .stale
                || status.phase == .waitingForRefresh {
                Button("Retry reminder check") { Task { await retry() } }
                    .accessibilityIdentifier("settings-reminder-retry")
            }
            Text("Scheduled means accepted by iOS. "
                + "Focus, notification settings and device availability can affect delivery.")
                .foregroundStyle(.secondary)
        }
        .font(.caption)
    }

    private func requestLabel(_ request: StudyReminderRequest) -> String {
        let kind = request.kind == .review ? "Reviews" : "Lessons"
        let date = request.date.formatted(date: .abbreviated, time: .shortened)
        return "\(kind): \(date) · \(request.count) at last refresh"
    }

    private var message: String {
        switch status.phase {
        case .disabled: "Study reminders are off."
        case .waitingForRefresh: "Open Today and refresh to plan reminders from current study data."
        case .permissionDenied: "Reminders are enabled, but notification permission is blocked in iOS Settings."
        case .permissionNotRequested: "Notification permission has not been requested."
        case .scheduling: "Checking reminder requests…"
        case .scheduled: "Reminders are scheduled from the last verified refresh."
        case .empty: noPlanMessage
        case .stale: "Reminders are paused. Retry the account check; if access changed, sync again in Data and Account."
        case .failed: failureMessage
        }
    }

    private var noPlanMessage: String {
        switch status.noPlanReason {
        case .reviewsDisabled: "Review alerts are off, and no lesson reminder is eligible."
        case .belowMinimum: "The observed future review count is below your saved minimum."
        case .accessExpiresBeforePlan: "Known account access expires before the next eligible reminder."
        default: "No future reminder is eligible from the last verified refresh."
        }
    }

    private var failureMessage: String {
        switch status.issue {
        case .preferencesUnavailable: "Saved reminder preferences could not be read. No new reminder was scheduled."
        case .badgeResetFailed: "The old app badge could not be cleared. Accepted reminders are listed below."
        case .pendingReadbackFailed: "Some requests could not be confirmed in iOS. Confirmed requests are listed below."
        default: "Some reminders could not be scheduled. Accepted requests are listed below."
        }
    }
}
