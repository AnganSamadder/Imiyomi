import Foundation
import Testing
@testable import WaniKani
@testable import WaniKaniCore

@MainActor
struct ProgressRouteEntryTests {
    @Test
    func reentryReadsConfirmedSnapshotWithoutChangingSyncOrWidgetSelection() async throws {
        let before = makeSnapshot(hasAcceptedStudy: false)
        let after = makeSnapshot(hasAcceptedStudy: true)
        try #require(before.srsCategories[.apprentice]?.total == 1)
        try #require(after.srsCategories[.apprentice]?.total == 2)
        try #require(after.summary(for: .today).completed == 1)
        let repository = RouteEntryProgressRepository(snapshot: before)
        let model = makeModel(repository: repository)
        await enterRoute(model)
        try #require(model.snapshot == before)
        model.itemSpreadDisplay = .graph
        model.selectLevel(3)
        model.heatMapViewModel.setMode(.year)
        let heatMapConfiguration = model.heatMapViewModel.configuration
        let comparisons = model.reviewComparisons
        await repository.replaceSnapshot(after)

        await enterRoute(model)

        #expect(model.snapshot == after)
        #expect(model.snapshot?.srsCategories[.apprentice]?.total == 2)
        #expect(model.snapshot?.summary(for: .today).completed == 1)
        #expect(model.snapshot?.lastSyncDate == before.lastSyncDate)
        #expect(model.selectedLevel == 3)
        #expect(model.itemSpreadDisplay == .graph)
        #expect(model.heatMapViewModel.configuration == heatMapConfiguration)
        #expect(model.reviewComparisons == comparisons)
        #expect(await repository.readCount == 2)
    }

    @Test
    func reentryFailureRetainsLoadedSnapshotWithoutAutomaticRetry() async throws {
        let before = makeSnapshot(hasAcceptedStudy: false)
        let repository = RouteEntryProgressRepository(snapshot: before)
        let model = makeModel(repository: repository)
        await enterRoute(model)
        try #require(model.snapshot == before)
        await repository.failReads()

        await enterRoute(model)

        #expect(model.snapshot == before)
        #expect(model.state == .loaded)
        #expect(model.errorMessage == NetworkError.noConnection.localizedDescription)
        #expect(model.isRefreshing == false)
        #expect(await repository.readCount == 2)
    }

    @Test(.timeLimit(.minutes(1)))
    func failedRefreshStaysStaleThroughHeldAndCancelledRetryUntilSuccess() async throws {
        let before = makeSnapshot(hasAcceptedStudy: true)
        let after = makeSnapshot(hasAcceptedStudy: false)
        try #require(before.summary(for: .today).completed == 1)
        try #require(before.srsCategories[.apprentice]?.total == 2)
        try #require(before != after)
        let (model, repository) = try await modelAfterFailedRefresh(snapshot: before)
        await repository.resumeReads()
        await repository.replaceSnapshot(after)
        await repository.holdNextRead()
        let retry = Task { await model.refresh() }
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(2))
        while await !repository.isHoldingRead, clock.now < deadline {
            try await Task.sleep(for: .milliseconds(1))
        }
        let isHeld = await repository.isHoldingRead
        #expect(isHeld, "The retry must reach its hold before checking freshness")
        if !isHeld {
            retry.cancel()
            await repository.releaseHeldRead(with: after)
            await retry.value
            return
        }
        #expect(model.snapshot == before)
        #expect(model.isSnapshotStale)
        #expect(model.state == .loaded)
        #expect(model.isRefreshing)
        #expect(model.errorMessage == nil)
        #expect(await repository.readCount == 3)

        let otherModel = await independentLoadedModel(snapshot: after)

        retry.cancel()
        await repository.releaseHeldRead(with: after)
        await retry.value

        #expect(model.snapshot == before)
        #expect(model.isSnapshotStale)
        #expect(model.state == .loaded && model.isRefreshing == false)
        #expect(model.errorMessage == nil)
        #expect(otherModel.snapshot == after)
        #expect(otherModel.isSnapshotStale == false)

        await model.refresh()

        #expect(model.snapshot == after)
        #expect(model.snapshot?.srsCategories[.apprentice]?.total == 1)
        #expect(model.snapshot?.activityCoverage == .retainedLocalHistory)
        #expect(model.snapshot?.lastSyncDate == before.lastSyncDate)
        #expect(model.isSnapshotStale == false)
        #expect(model.state == .loaded && model.isRefreshing == false)
        #expect(model.errorMessage == nil)
        #expect(await repository.readCount == 4)
        #expect(await repository.maximumConcurrentReads == 1)
    }

    private func modelAfterFailedRefresh(
        snapshot: ProgressSnapshot
    ) async throws -> (ProgressOverviewViewModel, RouteEntryProgressRepository) {
        let repository = RouteEntryProgressRepository(snapshot: snapshot)
        let model = makeModel(repository: repository)
        #expect(model.isSnapshotStale == false)
        #expect(model.snapshot == nil)
        await enterRoute(model)
        try #require(model.snapshot == snapshot)
        #expect(model.isSnapshotStale == false)
        await repository.failReads()

        await model.refresh()

        #expect(model.snapshot == snapshot)
        #expect(model.isSnapshotStale)
        #expect(model.state == .loaded)
        #expect(model.errorMessage == NetworkError.noConnection.localizedDescription)
        #expect(model.isRefreshing == false)
        return (model, repository)
    }

    private func independentLoadedModel(snapshot: ProgressSnapshot) async -> ProgressOverviewViewModel {
        let model = makeModel(repository: RouteEntryProgressRepository(snapshot: snapshot))
        #expect(model.snapshot == nil)
        #expect(model.isSnapshotStale == false)
        await enterRoute(model)
        #expect(model.snapshot == snapshot)
        #expect(model.isSnapshotStale == false)

        return model
    }

    @Test(.timeLimit(.minutes(1)))
    func cancelledHeldReadAllowsFreshReentryAndCancelledWaiterDetaches() async throws {
        let before = makeSnapshot(hasAcceptedStudy: false)
        let after = makeSnapshot(hasAcceptedStudy: true)
        let repository = RouteEntryProgressRepository(snapshot: before)
        let model = makeModel(repository: repository)
        await enterRoute(model)
        try #require(model.snapshot == before)
        await repository.holdNextRead()
        let oldRead = Task { await model.refresh() }
        let clock = ContinuousClock()
        let holdDeadline = clock.now.advanced(by: .seconds(2))
        while await !repository.isHoldingRead, clock.now < holdDeadline {
            try await Task.sleep(for: .milliseconds(1))
        }
        let ownerIsHeld = await repository.isHoldingRead
        #expect(ownerIsHeld)
        if !ownerIsHeld {
            oldRead.cancel()
            await repository.releaseHeldRead(with: before)
            await oldRead.value
            return
        }
        oldRead.cancel()

        let cancelledCompletion = RouteEntryCompletionProbe()
        let cancelledEntry = Task {
            await enterRoute(model)
            await cancelledCompletion.finish()
        }
        let cancelledWaiterRegistered = await waitForFetchWaiter(model)
        #expect(cancelledWaiterRegistered, "Cancellation must follow actual waiter registration")
        cancelledEntry.cancel()
        let cancellationDeadline = clock.now.advanced(by: .seconds(2))
        while await !cancelledCompletion.isFinished, clock.now < cancellationDeadline {
            try await Task.sleep(for: .milliseconds(1))
        }
        #expect(await cancelledCompletion.isFinished, "The waiter must detach before the owner is released")
        #expect(await repository.isHoldingRead)
        #expect(await repository.readCount == 2)

        let activeEntry = Task { await enterRoute(model) }
        let activeWaiterRegistered = await waitForFetchWaiter(model)
        #expect(activeWaiterRegistered, "Reentry must join before the cancelled owner is released")
        #expect(await repository.readCount == 2)
        await repository.replaceSnapshot(after)
        await repository.releaseHeldRead(with: before)
        await oldRead.value
        await cancelledEntry.value
        await activeEntry.value

        #expect(model.snapshot == after)
        #expect(model.snapshot?.lastSyncDate == before.lastSyncDate)
        #expect(model.state == .loaded)
        #expect(model.isRefreshing == false)
        #expect(model.errorMessage == nil)
        #expect(await repository.readCount == 3)
        #expect(await repository.maximumConcurrentReads == 1)
    }

    @Test
    func reentryAfterInitialFailureRetriesWithoutToolbarButton() async throws {
        let snapshot = makeSnapshot(hasAcceptedStudy: false)
        let repository = RouteEntryProgressRepository(snapshot: snapshot)
        let model = makeModel(repository: repository)
        await repository.failReads()
        await enterRoute(model)
        #expect(model.snapshot == nil)
        #expect(model.isSnapshotStale == false)
        await repository.resumeReads()

        await enterRoute(model)

        #expect(model.state == .loaded)
        #expect(model.snapshot == snapshot)
        #expect(model.errorMessage == nil)
        #expect(await repository.readCount == 2)
    }

    @Test(arguments: [false, true])
    func foregroundWhileReadIsHeldCoalescesOneFollowup(isRefresh: Bool) async throws {
        let repository = RouteEntryProgressRepository(snapshot: makeSnapshot(hasAcceptedStudy: false))
        let model = makeModel(repository: repository)
        if isRefresh { await model.loadForRouteEntry() }
        await repository.holdNextRead()
        let owner = Task { await model.loadForRouteEntry() }
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(2))
        while await !repository.isHoldingRead, clock.now < deadline {
            try await Task.sleep(for: .milliseconds(1))
        }
        let isHeld = await repository.isHoldingRead
        #expect(isHeld, "The request must reach its hold before foreground events")
        if !isHeld {
            owner.cancel()
            await repository.releaseHeldRead(with: makeSnapshot(hasAcceptedStudy: false))
            await owner.value
            return
        }
        var intent = AppForegroundRefreshIntent()
        intent.didEnterBackground()
        let consumedDuringFirstRead = intent.consumeIfReady(
            isActive: true, isVisible: true, isFetching: model.isFetching
        )
        #expect(consumedDuringFirstRead == false)
        #expect(intent.isPending)
        intent.didEnterBackground()
        let consumedDuringSecondRead = intent.consumeIfReady(
            isActive: true, isVisible: true, isFetching: model.isFetching
        )
        #expect(consumedDuringSecondRead == false)
        #expect(await repository.readCount == (isRefresh ? 2 : 1))
        let after = makeSnapshot(hasAcceptedStudy: true)
        await repository.replaceSnapshot(after)
        await repository.releaseHeldRead(with: makeSnapshot(hasAcceptedStudy: false))
        await owner.value

        let consumedAfterRead = intent.consumeIfReady(
            isActive: true, isVisible: true, isFetching: model.isFetching
        )
        #expect(consumedAfterRead)
        await model.loadForRouteEntry()
        let consumedAgain = intent.consumeIfReady(
            isActive: true, isVisible: true, isFetching: model.isFetching
        )
        #expect(consumedAgain == false)
        #expect(await repository.readCount == (isRefresh ? 3 : 2))
        #expect(await repository.maximumConcurrentReads == 1)
        #expect(model.snapshot == after)
    }

    private func waitForFetchWaiter(_ model: ProgressOverviewViewModel) async -> Bool {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(2))
        while await model.pendingFetchWaiterCount != 1, clock.now < deadline {
            try? await Task.sleep(for: .milliseconds(1))
        }
        return await model.pendingFetchWaiterCount == 1
    }

    private func enterRoute(_ model: ProgressOverviewViewModel) async {
        await model.loadForRouteEntry()
    }

    private func makeModel(repository: RouteEntryProgressRepository) -> ProgressOverviewViewModel {
        ProgressOverviewViewModel(
            repository: repository,
            clock: RouteEntryClock(),
            calendar: calendar
        )
    }

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        return calendar
    }

    private func makeSnapshot(hasAcceptedStudy: Bool) -> ProgressSnapshot {
        let now = RouteEntryClock().currentDate()
        let subjects = [SubjectType.radical, .kanji].enumerated().map { index, type in
            SubjectSnapshot(
                id: index + 1, object: type.rawValue, characters: nil,
                slug: "route-entry-\(index)", level: 4, meanings: [], readings: []
            )
        }
        let assignments = subjects.enumerated().map { index, subject in
            let isStarted = index == 1 || hasAcceptedStudy
            return AssignmentSnapshot(
                id: subject.id + 100, subjectID: subject.id,
                subjectType: index == 0 ? .radical : .kanji,
                srsStage: isStarted ? 2 : 0, availableAt: nil,
                unlockedAt: now.addingTimeInterval(-86_400),
                startedAt: isStarted ? now.addingTimeInterval(-60) : nil,
                passedAt: nil, burnedAt: nil, hidden: false
            )
        }
        let reviews = hasAcceptedStudy ? [ReviewData(
            createdAt: now, assignmentID: 102, subjectID: 2,
            spacedRepetitionSystemID: 1, startingSRSStage: 1, endingSRSStage: 2,
            incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0
        )] : []
        return ProgressSnapshot(
            currentLevel: 4, accountStartedAt: now.addingTimeInterval(-86_400 * 30),
            subjects: subjects, assignments: assignments, reviews: reviews,
            reviewStatistics: [], lastSyncDate: now.addingTimeInterval(-300),
            now: now, calendar: calendar
        )
    }
}

private struct RouteEntryClock: DashboardClock {
    func currentDate() -> Date { Date(timeIntervalSince1970: 1_791_288_000) }
}

private actor RouteEntryProgressRepository: ProgressRepositoryProtocol {
    private var snapshot: ProgressSnapshot
    private var shouldFail = false
    private var shouldHoldNextRead = false
    private var heldRead: CheckedContinuation<ProgressSnapshot, Never>?
    private var heldReadWaiters: [CheckedContinuation<Void, Never>] = []
    private var concurrentReads = 0
    private(set) var readCount = 0
    private(set) var maximumConcurrentReads = 0
    var isHoldingRead: Bool { heldRead != nil }

    init(snapshot: ProgressSnapshot) { self.snapshot = snapshot }

    func replaceSnapshot(_ snapshot: ProgressSnapshot) { self.snapshot = snapshot }
    func failReads() { shouldFail = true }
    func resumeReads() { shouldFail = false }
    func holdNextRead() { shouldHoldNextRead = true }

    func fetchProgress(now: Date) async throws -> ProgressSnapshot {
        readCount += 1
        concurrentReads += 1
        maximumConcurrentReads = max(maximumConcurrentReads, concurrentReads)
        defer { concurrentReads -= 1 }
        if shouldFail { throw NetworkError.noConnection }
        if shouldHoldNextRead {
            shouldHoldNextRead = false
            return await withCheckedContinuation { continuation in
                heldRead = continuation
                let waiters = heldReadWaiters
                heldReadWaiters.removeAll()
                waiters.forEach { $0.resume() }
            }
        }
        return snapshot
    }

    func waitForHeldRead() async {
        guard heldRead == nil else { return }
        await withCheckedContinuation { heldReadWaiters.append($0) }
    }

    func releaseHeldRead(with snapshot: ProgressSnapshot) {
        let continuation = heldRead
        heldRead = nil
        continuation?.resume(returning: snapshot)
    }
}

private actor RouteEntryCompletionProbe {
    private(set) var isFinished = false
    func finish() { isFinished = true }
}
