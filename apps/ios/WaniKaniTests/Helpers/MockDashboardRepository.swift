import Foundation
import WaniKaniCore

public final class MockDashboardRepository: DashboardRepositoryProtocol, @unchecked Sendable {
    public var mockSummary: Summary?
    public var mockAssignments: [AssignmentSnapshot] = []
    public var mockProgress: DashboardProgressSnapshot = .empty
    public var error: Error?

    public init() {}

    public func fetchDashboardSummary() async throws -> Summary {
        if let error = error { throw error }
        guard let mockSummary = mockSummary else {
            throw NSError(domain: "MockDashboardRepository", code: 0, userInfo: [NSLocalizedDescriptionKey: "Mock summary not set"])
        }
        return mockSummary
    }

    public func fetchDashboardAssignments() async throws -> [AssignmentSnapshot] {
        if let error { throw error }
        return mockAssignments
    }

    public func fetchDashboardProgress(now _: Date) async throws -> DashboardProgressSnapshot {
        if let error { throw error }
        return mockProgress
    }
}
