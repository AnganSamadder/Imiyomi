import Foundation

public protocol SummaryRepositoryProtocol: Sendable {
    /// Fetches the current summary of lessons and reviews.
    /// - Returns: A `Summary` object containing the latest statistics.
    func fetchSummary() async throws -> Summary
}
