import Foundation

public protocol DashboardRepositoryProtocol: Sendable {
    func fetchDashboardSummary() async throws -> Summary
    func fetchDashboardAssignments() async throws -> [AssignmentSnapshot]
    func fetchDashboardProgress(now: Date) async throws -> DashboardProgressSnapshot
}
