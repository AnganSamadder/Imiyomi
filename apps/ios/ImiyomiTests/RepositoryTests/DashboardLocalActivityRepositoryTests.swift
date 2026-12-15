import Foundation
import SwiftData
import Testing
@testable import WaniKaniCore

// Production-component checks run only in the OS network-denied child lane.
// Stores are in-memory; the summary dependency cannot issue a request.
@MainActor
struct DashboardLocalActivityRepositoryTests {
    @Test("Today propagates checked history read failure instead of reporting zero")
    func checkedReadFailurePropagates() async throws {
        let persistence = PersistenceManager(
            inMemory: true,
            recentMistakeReviewFetcher: { try $0.fetch(FetchDescriptor<PersistentReview>()) },
            retainedReviewActivityFetcher: { _ in throw DashboardHistoryContractError.readUnavailable }
        )
        await #expect(throws: DashboardHistoryContractError.readUnavailable) {
            try await repository(persistence).fetchDashboardProgress(now: referenceDate)
        }
    }

    @Test("Today rejects a retained review without a completion date instead of dropping it")
    func missingCompletionDateDoesNotBecomeZero() async throws {
        let persistence = PersistenceManager(inMemory: true)
        try persistence.saveSubmittedReview(review(assignmentID: 41, completedAt: referenceDate))
        let row = try #require(persistence.context.fetch(FetchDescriptor<PersistentReview>()).first)
        row.createdAt = nil
        try persistence.save()

        await #expect(throws: RetainedReviewActivityReadError.missingCompletionDate) {
            try await repository(persistence).fetchDashboardProgress(now: referenceDate)
        }
    }

    @Test("Today preserves accepted ID-zero reviews and current-calendar inclusive day boundaries")
    func retainedCountsSurviveReconstructionWithoutPendingActivity() async throws {
        let persistence = PersistenceManager(inMemory: true)
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: referenceDate)
        let previousDay = try #require(calendar.date(byAdding: .day, value: -1, to: today))
        let now = today.addingTimeInterval(12 * 60 * 60)
        let dates = [previousDay.addingTimeInterval(-1), previousDay, today, now, now.addingTimeInterval(1)]
        for (index, date) in dates.enumerated() {
            try persistence.saveSubmittedReview(review(assignmentID: 100 + index, completedAt: date))
        }
        let prepared = ReviewMutationSnapshot.prepared(
            ReviewMutationPayload(
                assignmentID: 200,
                subjectID: 420,
                subjectType: "radical",
                incorrectMeaningAnswers: 0,
                incorrectReadingAnswers: 0,
                createdAt: now
            ),
            updatedAt: now
        )
        try persistence.saveReviewMutation(prepared)
        try #require(persistence.context.fetch(FetchDescriptor<PersistentReview>()).count == 5)

        let original = try await repository(persistence).fetchDashboardProgress(now: now)
        let reconstructed = try await repository(persistence).fetchDashboardProgress(now: now)

        #expect(original.reviewsCompletedToday == 2)
        #expect(original.reviewsCompletedPreviousDay == 1)
        #expect(reconstructed == original)
        #expect(try persistence.fetchReviewMutation(assignmentID: 200) == prepared)
        #expect(try persistence.fetchRetainedReviewActivityChecked().count == 5)
    }

    private var referenceDate: Date { Date(timeIntervalSince1970: 1_791_300_000) }

    private func repository(_ persistence: PersistenceManager) -> DashboardRepository {
        DashboardRepository(summaryRepository: UnusedDashboardSummary(), persistenceManager: persistence)
    }

    private func review(assignmentID: Int, completedAt: Date) -> Review {
        Review(
            id: 0,
            object: "review",
            url: "https://api.wanikani.com/v2/reviews/0",
            dataUpdatedAt: completedAt,
            data: ReviewData(
                createdAt: completedAt,
                assignmentID: assignmentID,
                subjectID: 420,
                spacedRepetitionSystemID: 1,
                startingSRSStage: 1,
                endingSRSStage: 2,
                incorrectMeaningAnswers: 0,
                incorrectReadingAnswers: 0
            )
        )
    }
}

private struct UnusedDashboardSummary: SummaryRepositoryProtocol {
    func fetchSummary() async throws -> Summary {
        Issue.record("Dashboard progress must not request a summary")
        throw DashboardHistoryContractError.unexpectedSummaryRead
    }
}

private enum DashboardHistoryContractError: Error, Equatable {
    case readUnavailable
    case unexpectedSummaryRead
}
