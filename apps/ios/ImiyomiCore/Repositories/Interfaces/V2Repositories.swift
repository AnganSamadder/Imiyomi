import Foundation

public protocol ReviewHistoryRepositoryProtocol: Sendable {
    func fetchDailyReviewCounts(from: Date, to: Date) async throws -> [Date: Int]
    func fetchSRSStageCounts() async throws -> SRSStageCounts
}

public protocol PendingReviewRepositoryProtocol: Sendable {
    func fetchPendingReviews() async throws -> [PendingReviewSnapshot]
    func upsertPendingReview(_ pending: PendingReviewSnapshot) async throws
    func deletePendingReview(assignmentId: Int) async throws
    func countHalfCompletions() async throws -> Int
    func prunePendingReviews(validAssignmentIDs: Set<Int>) async throws
}
