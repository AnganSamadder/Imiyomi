import XCTest
import WaniKaniCore
@testable import WaniKani

@MainActor
final class DashboardRefreshOwnershipTests: XCTestCase {
    func test_cancelledInitialReadDoesNotPublishLateSummaryOrScheduleNotifications() async {
        let repository = HeldHeaderDashboardRepository(holdRead: 1)
        let scheduler = HeaderNotificationRecorder()
        let model = DashboardHomeViewModel(repository: repository, notificationScheduler: scheduler)
        let load = Task { await model.load() }
        await repository.waitUntilHeld()

        load.cancel()
        await repository.release()
        await load.value

        XCTAssertEqual(model.state, .idle)
        XCTAssertNil(model.forecast)
        XCTAssertNil(model.refreshErrorMessage)
        XCTAssertEqual(scheduler.reconciliations, 0)
    }

    func test_cancelledRefreshRetainsPreviouslyVisibleSummary() async {
        let repository = HeldHeaderDashboardRepository(holdRead: 2)
        let scheduler = HeaderNotificationRecorder()
        let model = DashboardHomeViewModel(repository: repository, notificationScheduler: scheduler)
        await model.load()
        XCTAssertEqual(model.lessonsCount, 1)
        let refresh = Task { await model.refresh() }
        await repository.waitUntilHeld()

        refresh.cancel()
        await repository.release()
        await refresh.value

        XCTAssertEqual(model.state, .loaded)
        XCTAssertEqual(model.lessonsCount, 1)
        XCTAssertFalse(model.isRefreshing)
        XCTAssertNil(model.refreshErrorMessage)
        XCTAssertEqual(scheduler.reconciliations, 1)
    }

    func test_reentryJoinsCancelledInitialReadAndLoadsFreshSummary() async {
        let repository = HeldHeaderDashboardRepository(holdRead: 1)
        let model = DashboardHomeViewModel(repository: repository)
        let load = Task { await model.load() }
        await repository.waitUntilHeld()
        load.cancel()
        let started = AsyncStream<Void>.makeStream()
        let reentry = Task {
            started.continuation.yield(())
            await model.load()
        }
        var starts = started.stream.makeAsyncIterator()
        await starts.next()
        await repository.release()
        await load.value
        await reentry.value

        XCTAssertEqual(model.state, .loaded)
        XCTAssertEqual(model.lessonsCount, 2)
        let reads = await repository.readCount
        XCTAssertEqual(reads, 2)
    }

    func test_cancelledReentryFinishesWithoutCancellingHeldOwner() async {
        let repository = HeldHeaderDashboardRepository(holdRead: 1)
        let model = DashboardHomeViewModel(repository: repository)
        let owner = Task { await model.load() }
        await repository.waitUntilHeld()
        let started = AsyncStream<Void>.makeStream()
        let reentry = Task {
            started.continuation.yield(())
            await model.load()
        }
        var starts = started.stream.makeAsyncIterator()
        await starts.next()
        reentry.cancel()
        await reentry.value
        XCTAssertEqual(model.state, .loading)
        let reads = await repository.readCount
        XCTAssertEqual(reads, 1)
        await repository.release()
        await owner.value
        XCTAssertEqual(model.state, .loaded)
        XCTAssertEqual(model.lessonsCount, 1)
    }

    func test_hiddenUpcomingKeepsRecoveryVisibleWithoutPermanentStatusCard() async {
        let repository = MockDashboardRepository()
        repository.mockSummary = Summary(
            object: "report", url: "https://api.wanikani.com/v2/summary", dataUpdatedAt: nil,
            data: SummaryData(lessons: [], reviews: [], nextReviewsAt: nil)
        )
        let model = DashboardHomeViewModel(repository: repository)
        model.setWidget(.upcoming, isVisible: false)
        XCTAssertTrue(model.shouldShowStandaloneLifecycleControls)
        await model.load()
        XCTAssertFalse(model.shouldShowStandaloneLifecycleControls)
        repository.error = NetworkError.noConnection
        await model.refresh()
        XCTAssertTrue(model.shouldShowStandaloneLifecycleControls)
        XCTAssertNotNil(model.refreshErrorMessage)
        repository.error = nil
        await model.refresh()
        XCTAssertFalse(model.shouldShowStandaloneLifecycleControls)
    }

}

@MainActor
private final class HeaderNotificationRecorder: DashboardNotificationScheduling {
    var reconciliations = 0
    func reconcile(_ reconciliation: DashboardNotificationReconciliation) async {
        reconciliations += 1
    }
}

private actor HeldHeaderDashboardRepository: DashboardRepositoryProtocol {
    let holdRead: Int
    private(set) var readCount = 0
    private var held: CheckedContinuation<Void, Never>?
    private var observers: [CheckedContinuation<Void, Never>] = []

    init(holdRead: Int) { self.holdRead = holdRead }

    func fetchDashboardSummary() async throws -> Summary {
        readCount += 1
        let count = readCount
        if count == holdRead {
            await withCheckedContinuation { continuation in
                held = continuation
                let pending = observers
                observers.removeAll()
                pending.forEach { $0.resume() }
            }
        }
        return Summary(
            object: "report", url: "https://api.wanikani.com/v2/summary", dataUpdatedAt: nil,
            data: SummaryData(
                lessons: [LessonSummary(availableAt: .distantPast, subjectIDs: Array(1...count))],
                reviews: [], nextReviewsAt: nil
            )
        )
    }

    func fetchDashboardAssignments() async throws -> [AssignmentSnapshot] { [] }
    func fetchDashboardProgress(now: Date) async throws -> DashboardProgressSnapshot { .empty }
    func waitUntilHeld() async {
        guard held == nil else { return }
        await withCheckedContinuation { observers.append($0) }
    }
    func release() {
        held?.resume()
        held = nil
    }
}
