import Foundation
import WaniKaniCore

// MARK: - MockSummaryRepository
public final class MockSummaryRepository: SummaryRepositoryProtocol, @unchecked Sendable {
    public var mockSummary: Summary?
    public var error: Error?

    public init() {}

    public func fetchSummary() async throws -> Summary {
        if let error = error { throw error }
        guard let mockSummary = mockSummary else {
            throw NSError(domain: "MockSummaryRepository", code: 0, userInfo: [NSLocalizedDescriptionKey: "Mock summary not set"])
        }
        return mockSummary
    }
}
