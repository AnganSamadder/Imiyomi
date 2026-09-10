import Foundation
import SwiftUI
import WaniKaniCore

enum ProgressEmptyStatePresentation: Equatable {
    case notStarted(level: Int)
    case noHistory
    case historyUnavailable

    static func resolve(for snapshot: ProgressSnapshot) -> Self {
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
        if snapshot.currentLevel == 1 {
            return .notStarted(level: 1)
        }
        return .noHistory
    }

    var title: String {
        switch self {
        case .notStarted(let level):
            "Level \(level) · Ready to begin"
        case .noHistory:
            "No progress history"
        case .historyUnavailable:
            "Progress history unavailable"
        }
    }

    var message: String {
        switch self {
        case .notStarted(let level):
            "No lesson or review history yet. Start your Level \(level) lessons when you’re ready."
        case .noHistory:
            "No lesson or review history is available for this account. Refresh after your next study session."
        case .historyUnavailable:
            "Study activity exists, but this snapshot has no subjects or assignments to summarize. Try refreshing."
        }
    }

    var accessibilityLabel: String {
        switch self {
        case .notStarted(let level):
            "Level \(level). Ready to begin. No lesson or review history yet."
        case .noHistory:
            "Progress history empty. No lesson or review history is available for this account."
        case .historyUnavailable:
            "Progress history unavailable. Study activity exists, but there are no subjects or assignments to summarize."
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
