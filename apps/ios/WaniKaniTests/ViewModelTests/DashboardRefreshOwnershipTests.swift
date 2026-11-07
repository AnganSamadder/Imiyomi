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
        await waitForHeldRead(repository)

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
        await waitForHeldRead(repository)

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
        await waitForHeldRead(repository)
        load.cancel()
        let reentry = Task { await model.load() }
        await waitForFetchWaiter(model)
        let readsWhileHeld = await repository.readCount
        XCTAssertEqual(readsWhileHeld, 1)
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
        await waitForHeldRead(repository)
        let cancelledWaiterFinished = expectation(description: "Waiter cancels while owner remains held")
        let reentry = Task {
            await model.load()
            cancelledWaiterFinished.fulfill()
        }
        await waitForFetchWaiter(model)
        reentry.cancel()
        await fulfillment(of: [cancelledWaiterFinished], timeout: 2)
        XCTAssertEqual(model.state, .loading)
        let reads = await repository.readCount
        XCTAssertEqual(reads, 1)
        await repository.release()
        await owner.value
        await reentry.value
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

    func test_foregroundDuringHeldReadPerformsOneFollowupAfterOwnerCompletes() async {
        for heldRead in [1, 2] {
            let repository = HeldHeaderDashboardRepository(holdRead: heldRead)
            let model = DashboardHomeViewModel(repository: repository)
            if heldRead == 2 { await model.load() }
            let owner = Task {
                if heldRead == 1 { await model.load() } else { await model.refresh() }
            }
            await waitForHeldRead(repository)
            var intent = AppForegroundRefreshIntent()
            intent.didEnterBackground()
            XCTAssertFalse(intent.consumeIfReady(isActive: true, isVisible: true, isFetching: model.isFetching))
            XCTAssertTrue(intent.isPending)
            // Repeated foreground transitions while held still request only one followup.
            intent.didEnterBackground()
            XCTAssertFalse(intent.consumeIfReady(isActive: true, isVisible: true, isFetching: model.isFetching))
            let heldReads = await repository.readCount
            XCTAssertEqual(heldReads, heldRead)
            await repository.release()
            await owner.value

            XCTAssertTrue(intent.consumeIfReady(isActive: true, isVisible: true, isFetching: model.isFetching))
            await model.refresh()
            XCTAssertFalse(intent.consumeIfReady(isActive: true, isVisible: true, isFetching: model.isFetching))
            let finalReads = await repository.readCount
            XCTAssertEqual(finalReads, heldRead + 1)
            XCTAssertEqual(model.lessonsCount, heldRead + 1)
        }
    }

    func test_confirmedStudyDuringHeldReadFetchesANewReminderSnapshot() async throws {
        let fixture = ReminderTestFixture()
        let repository = HeldHeaderDashboardRepository(holdRead: 2)
        let runtime = AppStudyReminders(center: fixture.center, account: { fixture.owner },
            preference: { true }, verify: { _ in }, now: { fixture.date })
        await runtime.bootstrapSucceeded()
        let model = DashboardHomeViewModel(repository: repository,
            clock: FixedDashboardClock(date: fixture.date), notificationScheduler: runtime.makeScheduler())
        runtime.registerDashboard(model)
        await model.load()
        XCTAssertEqual(runtime.coordinator.status.requests.map(\.count), [1])
        let oldRefresh = Task { await model.refresh() }
        await waitForHeldRead(repository)
        runtime.studyDidConverge(for: fixture.owner)
        await waitForFetchWaiter(model)
        await repository.release()
        await oldRefresh.value
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(2))
        while runtime.coordinator.status.phase != .scheduled, clock.now < deadline {
            try await Task.sleep(for: .milliseconds(1))
        }
        let reads = await repository.readCount
        XCTAssertEqual(reads, 3, "Confirmed study needs a new snapshot after the old read drains")
        XCTAssertEqual(runtime.coordinator.status.phase, .scheduled)
        XCTAssertEqual(runtime.coordinator.status.requests.map(\.count), [3])
    }

    private func waitForHeldRead(_ repository: HeldHeaderDashboardRepository) async {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(2))
        while await !repository.isHeld, clock.now < deadline {
            try? await Task.sleep(for: .milliseconds(1))
        }
        let isHeld = await repository.isHeld
        XCTAssertTrue(isHeld, "The repository owner must reach its hold before lifecycle changes")
        if !isHeld { await repository.release() }
    }

    private func waitForFetchWaiter(_ model: DashboardHomeViewModel) async {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(2))
        while await model.pendingFetchWaiterCount != 1, clock.now < deadline {
            try? await Task.sleep(for: .milliseconds(1))
        }
        let registered = await model.pendingFetchWaiterCount
        XCTAssertEqual(registered, 1, "The waiter must be registered before cancellation or release")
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
    private var wasReleased = false
    var isHeld: Bool { held != nil }

    init(holdRead: Int) { self.holdRead = holdRead }

    func fetchDashboardSummary() async throws -> Summary {
        readCount += 1
        let count = readCount
        if count == holdRead, !wasReleased {
            await withCheckedContinuation { continuation in
                held = continuation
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
    func release() {
        wasReleased = true
        held?.resume()
        held = nil
    }
}
