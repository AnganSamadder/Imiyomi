import Foundation

protocol DashboardClock: Sendable {
    func currentDate() -> Date
    func sleep(until deadline: Date) async throws
}

extension DashboardClock {
    func sleep(until deadline: Date) async throws {
        let delay = max(0, deadline.timeIntervalSince(currentDate()))
        try await Task.sleep(for: .seconds(delay))
    }
}

struct SystemDashboardClock: DashboardClock {
    func currentDate() -> Date {
        Date()
    }
}
