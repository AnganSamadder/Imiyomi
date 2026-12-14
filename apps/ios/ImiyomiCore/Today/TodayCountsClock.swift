import Foundation

/// Time is read on the same actor as the presentation it drives.
@MainActor
public protocol TodayCountsClock: AnyObject {
    func currentDate() -> Date
    func sleep(until deadline: Date) async throws
}

@MainActor
public final class SystemTodayCountsClock: TodayCountsClock {
    public init() {}
    public func currentDate() -> Date { Date() }
    public func sleep(until deadline: Date) async throws {
        let delay = max(0, deadline.timeIntervalSince(currentDate()))
        try await Task.sleep(for: .seconds(delay))
    }
}
