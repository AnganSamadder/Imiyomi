import Foundation
import SwiftUI
import WaniKaniCore

enum ProgressEmptyStatePresentation: Equatable {
    case notStarted(level: Int)
    case noHistory
    case historyUnavailable

    /// Catalog availability must not hide known retained review counts.
    static func showsRetainedActivity(for snapshot: ProgressSnapshot) -> Bool {
        !snapshot.activityByDay.isEmpty || snapshot.periodSummaries.values.contains {
            $0.completed > 0 || $0.previousCompleted > 0
        }
    }

    static func resolve(for snapshot: ProgressSnapshot, hasCompleteStudyHistory: Bool = false) -> Self {
        let hasNoPeriodHistory = snapshot.periodSummaries.values.allSatisfy { summary in
            summary.completed == 0
                && summary.previousCompleted == 0
                && summary.correctPercentage == nil
                && summary.previousCorrectPercentage == nil
        }
        let hasNoSRSHistory = snapshot.srsStages.values.allSatisfy { $0.total == 0 }
        let hasNoVisibleHistory = snapshot.subjects.isEmpty
            && snapshot.assignments.isEmpty
            && snapshot.activityByDay.isEmpty
            && snapshot.daysStudied == 0
            && hasNoPeriodHistory
            && hasNoSRSHistory
            && !snapshot.hasReviewStatisticHistory
            && snapshot.criticalItems.isEmpty
            && snapshot.recentlyUnlocked.isEmpty
            && snapshot.recentlyBurned.isEmpty

        guard hasNoVisibleHistory else {
            return .historyUnavailable
        }
        if hasCompleteStudyHistory && snapshot.currentLevel == 1 {
            return .notStarted(level: 1)
        }
        return .noHistory
    }

    var title: String {
        switch self {
        case .notStarted(let level):
            "Level \(level) · Ready to begin"
        case .noHistory:
            "No retained activity"
        case .historyUnavailable:
            "Subject details unavailable"
        }
    }

    var message: String {
        switch self {
        case .notStarted(let level):
            "No lesson or review history yet. Start your Level \(level) lessons when you’re ready."
        case .noHistory:
            "No retained reviews or lesson start dates are available on this device. Earlier activity or reviews completed elsewhere may be missing."
        case .historyUnavailable:
            "Subject and assignment details are missing. Retained activity can still be shown, but percentages need subject details. Try refreshing."
        }
    }

    var accessibilityLabel: String {
        switch self {
        case .notStarted(let level):
            "Level \(level). Ready to begin. No lesson or review history yet."
        case .noHistory:
            "No retained activity on this device. Earlier activity or reviews completed elsewhere may be missing."
        case .historyUnavailable:
            "Subject details unavailable. Retained activity can still be shown, but percentages need subject details."
        }
    }

    var accessibilityIdentifier: String {
        switch self {
        case .notStarted:
            "progress-level-not-started"
        case .noHistory:
            "progress-empty"
        case .historyUnavailable:
            "progress-history-unavailable"
        }
    }

    var systemImage: String {
        switch self {
        case .notStarted:
            "sparkles"
        case .noHistory:
            "chart.bar.xaxis"
        case .historyUnavailable:
            "exclamationmark.triangle"
        }
    }
}

enum ProgressViewportReachabilityPolicy {
    static let heatMapSelectionTarget = "progress-heatmap-selection"

    static func shouldReserveTabBarClearance(
        dynamicTypeSize _: DynamicTypeSize,
        verticalSizeClass _: UserInterfaceSizeClass?
    ) -> Bool {
        true
    }

    static func scrollTarget(for selection: ProgressHeatMapSelection?) -> String? {
        selection == nil ? nil : heatMapSelectionTarget
    }
}

enum ProgressYearGridJumpPolicy {
    struct YearMonthScrollTarget: Hashable {
        let month: Date
    }

    static func target(
        for requestedMonth: Date,
        availableMonths: [Date],
        calendar: Calendar
    ) -> YearMonthScrollTarget? {
        let components = calendar.dateComponents([.year, .month], from: requestedMonth)
        guard let normalizedMonth = calendar.date(from: components),
              availableMonths.contains(normalizedMonth) else {
            return nil
        }
        return YearMonthScrollTarget(month: normalizedMonth)
    }
}
