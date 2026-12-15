#if DEBUG
import SwiftUI
import WaniKaniCore

/// Fixed, process-local scenarios. The factory never constructs a production adapter.
@MainActor
final class TodayFixtureController: ObservableObject {
    let clock = TodayFixtureClock()
    private let scenario: AccountFixtureScenario
    @Published private(set) var requestCount = 0
    @Published private(set) var pendingIDs: [Int] = []
    private var pending: [Int: (CheckedContinuation<Summary, Error>, Summary)] = [:]

    init(scenario: AccountFixtureScenario) { self.scenario = scenario }

    func repository(for token: String) -> any SummaryRepositoryProtocol {
        FixtureSummaryRepository(controller: self, replacement: token == "fixture-replacement-token")
    }

    func fetch(replacement: Bool) async throws -> Summary {
        requestCount += 1
        let id = requestCount
        if scenario == .todayInitialFailure && id == 1 { throw NetworkError.noConnection }
        if scenario == .todayRefreshFailure && id > 1 { throw NetworkError.serverError(statusCode: 503) }
        if scenario == .todayCooldown && id == 1 { throw NetworkError.rateLimited(retryAfter: 15) }
        let due = scenario == .todayClock ? clock.origin.addingTimeInterval(10) : clock.origin
        let lessons = scenario == .todayEmpty ? [] : Array(1...(replacement ? 6 : 2))
        let reviews = scenario == .todayEmpty ? [] : Array(10..<(replacement ? 17 : 13))
        let summary = Summary(object: "report", url: "https://api.wanikani.com/v2/summary", dataUpdatedAt: nil,
            data: SummaryData(lessons: [LessonSummary(availableAt: due, subjectIDs: lessons)],
                              reviews: [ReviewSummary(availableAt: due, subjectIDs: reviews)], nextReviewsAt: nil))
        if [.todaySuspended, .todayReplacement, .todaySaveFailure, .todayDeleteFailure].contains(scenario) {
            // Deliberately ignores cancellation: the model must reject late account work.
            return try await withCheckedThrowingContinuation { continuation in
                pending[id] = (continuation, summary)
                pendingIDs = pending.keys.sorted()
            }
        }
        return summary
    }

    func complete(_ id: Int?) {
        guard let id, let (continuation, summary) = pending.removeValue(forKey: id) else { return }
        pendingIDs = pending.keys.sorted()
        continuation.resume(returning: summary)
    }
}

@MainActor
private final class FixtureSummaryRepository: SummaryRepositoryProtocol {
    private let controller: TodayFixtureController
    private let replacement: Bool
    init(controller: TodayFixtureController, replacement: Bool) {
        self.controller = controller
        self.replacement = replacement
    }
    func fetchSummary() async throws -> Summary { try await controller.fetch(replacement: replacement) }
}

@MainActor
final class TodayFixtureClock: TodayCountsClock {
    let origin = Date(timeIntervalSince1970: 1_700_000_000)
    private var offset: TimeInterval = 0
    func currentDate() -> Date { origin.addingTimeInterval(offset) }
    func advance() { offset += 20 }
    func sleep(until deadline: Date) async throws {
        // Tests advance this frozen clock explicitly; cancellation ends the owned wait.
        try await Task.sleep(nanoseconds: 3_600_000_000_000)
    }
}

@MainActor
struct TodayFixtureControls: View {
    @ObservedObject var controller: TodayFixtureController
    @ObservedObject var model: TodayCountsModel

    var body: some View {
        Section("Offline test controls") {
            Text("Summary requests: \(controller.requestCount)")
                .accessibilityIdentifier("fixture-summary-requests")
            Button("Complete current counts") { controller.complete(controller.pendingIDs.last) }
                .disabled(controller.pendingIDs.isEmpty)
                .accessibilityIdentifier("fixture-summary-complete")
            Button("Release older counts") { controller.complete(controller.pendingIDs.first) }
                .disabled(controller.pendingIDs.isEmpty)
                .accessibilityIdentifier("fixture-summary-release-old")
            Button("Advance test time") {
                controller.clock.advance()
                model.clockChanged()
            }
            .accessibilityIdentifier("fixture-summary-advance-time")
        }
    }
}
/// Samples the real model before navigation can bind another account scope.
@MainActor
struct TodayFixtureEvidenceView: View {
    let model: TodayCountsModel
    let session: AccountSessionState
    @State private var sample = "Not sampled"

    var body: some View {
        Button("Inspect Today state") {
            let counts = model.counts == nil && model.fetchedAt == nil ? "cleared" : "retained"
            sample = "revision=\(session.revision); state=\(model.state); counts=\(counts)"
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(minHeight: 44)
        .accessibilityIdentifier("fixture-today-state")
        .accessibilityValue(sample)
    }
}
#endif
