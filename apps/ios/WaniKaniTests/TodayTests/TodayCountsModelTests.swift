import Combine
import Foundation
import XCTest
@testable import WaniKaniCore

@MainActor
final class TodayCountsModelTests: XCTestCase {
    private let origin = Date(timeIntervalSince1970: 1_700_000_000)

    func testLoadUsesResponseTimeAndRejectsDuplicateRead() async {
        let clock = HeldTodayClock(now: origin)
        let repository = HeldSummaryRepository()
        let model = boundModel(clock, repository)
        let load = Task { await model.activate() }
        await repository.waitForRequest(1)
        XCTAssertEqual(model.state, .loading)
        XCTAssertNil(model.counts)
        await model.refresh()
        XCTAssertEqual(repository.requestCount, 1)
        clock.now = origin.addingTimeInterval(20)
        repository.succeed(1, summary(lessonsAt: origin.addingTimeInterval(10)))
        await load.value
        XCTAssertEqual(model.counts, .init(lessons: 2, reviews: 0))
        XCTAssertEqual(model.fetchedAt, clock.now)
        XCTAssertEqual(model.state, .loaded)
        model.clearAccountState()
    }

    func testZeroCountsDifferFromInitialFailureAndRefreshFailureRetainsData() async {
        let clock = HeldTodayClock(now: origin)
        let repository = HeldSummaryRepository()
        let model = boundModel(clock, repository)
        let load = Task { await model.activate() }
        await repository.waitForRequest(1)
        repository.fail(1, NetworkError.noConnection)
        await load.value
        XCTAssertEqual(model.state, .failed)
        XCTAssertNil(model.counts)
        XCTAssertEqual(model.failure, .offline)
        let retry = Task { await model.refresh() }
        await repository.waitForRequest(2)
        repository.succeed(2, summary())
        await retry.value
        XCTAssertEqual(model.counts, .init(lessons: 0, reviews: 0))
        let fetchedAt = model.fetchedAt
        clock.now = origin.addingTimeInterval(5)
        let refresh = Task { await model.refresh() }
        await repository.waitForRequest(3)
        XCTAssertTrue(model.isRefreshing)
        repository.fail(3, NetworkError.serverError(statusCode: 503))
        await refresh.value
        XCTAssertEqual(model.state, .loaded)
        XCTAssertEqual(model.counts, .init(lessons: 0, reviews: 0))
        XCTAssertEqual(model.fetchedAt, fetchedAt)
        XCTAssertEqual(model.failure, .server)
        XCTAssertFalse(model.isRefreshing)
        model.clearAccountState()
    }

    func testAvailabilityWakeAndBackwardClockChangeRecalculateWithoutNetwork() async {
        let clock = HeldTodayClock(now: origin)
        let repository = HeldSummaryRepository()
        let model = boundModel(clock, repository)
        let load = Task { await model.activate() }
        await repository.waitForRequest(1)
        let boundary = origin.addingTimeInterval(10)
        repository.succeed(1, summary(lessonsAt: boundary, reviewsAt: boundary))
        await load.value
        await clock.waitForSleep(1)
        XCTAssertEqual(clock.deadlines[1], boundary)
        let changed = expectation(description: "both buckets become due")
        let observation = model.$counts.dropFirst().sink {
            if $0 == .init(lessons: 2, reviews: 3) { changed.fulfill() }
        }
        clock.resume(1, at: boundary)
        await fulfillment(of: [changed], timeout: 1)
        withExtendedLifetime(observation) {}
        XCTAssertEqual(repository.requestCount, 1)
        XCTAssertEqual(clock.sleepCount, 1)
        clock.now = origin
        model.clockChanged()
        XCTAssertEqual(model.counts, .init(lessons: 0, reviews: 0))
        await clock.waitForSleep(2)
        XCTAssertEqual(clock.deadlines[2], boundary)
        model.clearAccountState()
        clock.resume(2, at: boundary)
    }

    func testCooldownWakesWithNoFutureSummaryBucketsAndNeverRetriesAutomatically() async {
        let clock = HeldTodayClock(now: origin)
        let repository = HeldSummaryRepository()
        let model = boundModel(clock, repository)
        let load = Task { await model.activate() }
        await repository.waitForRequest(1)
        repository.succeed(1, summary())
        await load.value
        let refresh = Task { await model.refresh() }
        await repository.waitForRequest(2)
        repository.fail(2, NetworkError.rateLimited(retryAfter: 10))
        await refresh.value
        await clock.waitForSleep(1)
        let deadline = origin.addingTimeInterval(10)
        XCTAssertEqual(clock.deadlines[1], deadline)
        XCTAssertFalse(model.canRefresh)
        clock.now = deadline.addingTimeInterval(-0.1)
        XCTAssertEqual(model.retrySecondsRemaining(at: clock.now), 1)
        await model.refresh()
        XCTAssertEqual(repository.requestCount, 2)
        let expired = expectation(description: "retry deadline expires")
        let observation = model.$retryNotBefore.dropFirst().sink {
            if $0 == nil { expired.fulfill() }
        }
        clock.resume(1, at: deadline)
        await fulfillment(of: [expired], timeout: 1)
        observation.cancel()
        XCTAssertTrue(model.canRefresh)
        XCTAssertNil(model.retrySecondsRemaining(at: deadline))
        XCTAssertEqual(repository.requestCount, 2)
        XCTAssertEqual(clock.sleepCount, 1)
        let retry = Task { await model.refresh() }
        await repository.waitForRequest(3)
        repository.succeed(3, summary())
        await retry.value
        XCTAssertEqual(repository.requestCount, 3)
        model.clearAccountState()
    }

    func testClockCrossingBetweenCalculationAndSchedulingUpdatesCounts() async {
        let clock = HeldTodayClock(now: origin)
        let repository = HeldSummaryRepository()
        let model = boundModel(clock, repository)
        let load = Task { await model.activate() }
        await repository.waitForRequest(1)
        let deadline = origin.addingTimeInterval(10)
        repository.succeed(1, summary(lessonsAt: deadline, reviewsAt: deadline))
        await load.value
        await clock.waitForSleep(1)
        clock.datesOnRead = [deadline.addingTimeInterval(-0.001), deadline.addingTimeInterval(0.001)]
        model.clockChanged()
        XCTAssertTrue(clock.datesOnRead.isEmpty)
        XCTAssertEqual(model.counts, .init(lessons: 2, reviews: 3))
        XCTAssertEqual(repository.requestCount, 1)
        XCTAssertEqual(clock.sleepCount, 1)
        clock.resume(1, at: clock.now)
        await clock.waitForReturn(1)
        model.clearAccountState()
    }

    func testClockCrossingBetweenCalculationAndSchedulingExpiresEmptySummaryCooldown() async {
        let clock = HeldTodayClock(now: origin)
        let repository = HeldSummaryRepository()
        let model = boundModel(clock, repository)
        let load = Task { await model.activate() }
        await repository.waitForRequest(1)
        repository.succeed(1, summary())
        await load.value
        let refresh = Task { await model.refresh() }
        await repository.waitForRequest(2)
        repository.fail(2, NetworkError.rateLimited(retryAfter: 10))
        await refresh.value
        await clock.waitForSleep(1)
        let deadline = origin.addingTimeInterval(10)
        clock.datesOnRead = [deadline.addingTimeInterval(-0.001), deadline.addingTimeInterval(0.001)]
        model.clockChanged()
        XCTAssertTrue(clock.datesOnRead.isEmpty)
        XCTAssertNil(model.retryNotBefore)
        XCTAssertTrue(model.canRefresh)
        XCTAssertEqual(model.counts, .init(lessons: 0, reviews: 0))
        XCTAssertEqual(repository.requestCount, 2)
        XCTAssertEqual(clock.sleepCount, 1)
        clock.resume(1, at: clock.now)
        await clock.waitForReturn(1)
        model.clearAccountState()
    }

    func testClearAndRebindRejectLateOldAccountResponse() async {
        let clock = HeldTodayClock(now: origin)
        let old = HeldSummaryRepository()
        let current = HeldSummaryRepository()
        let model = boundModel(clock, old)
        let oldLoad = Task { await model.activate() }
        await old.waitForRequest(1)
        model.clearAccountState()
        model.bind(scopeID: UUID(), repository: current)
        let currentLoad = Task { await model.activate() }
        await current.waitForRequest(1)
        current.succeed(1, summary(reviewsAt: origin))
        await currentLoad.value
        old.succeed(1, summary(lessonsAt: origin))
        await oldLoad.value
        XCTAssertEqual(model.counts, .init(lessons: 0, reviews: 3))
        XCTAssertNil(model.failure)
        XCTAssertFalse(model.isRefreshing)
        model.clearAccountState()
    }

    func testOldSleeperCannotReplaceNewAccountsTimer() async {
        let clock = HeldTodayClock(now: origin)
        let first = HeldSummaryRepository()
        let second = HeldSummaryRepository()
        let model = boundModel(clock, first)
        let firstLoad = Task { await model.activate() }
        await first.waitForRequest(1)
        first.succeed(1, summary(lessonsAt: origin.addingTimeInterval(10)))
        await firstLoad.value
        await clock.waitForSleep(1)
        model.clearAccountState()
        model.bind(scopeID: UUID(), repository: second)
        let secondLoad = Task { await model.activate() }
        await second.waitForRequest(1)
        let deadline = origin.addingTimeInterval(20)
        second.succeed(1, summary(reviewsAt: deadline))
        await secondLoad.value
        await clock.waitForSleep(2)
        let changed = expectation(description: "new account timer remains authoritative")
        let observation = model.$counts.dropFirst().sink {
            if $0 == .init(lessons: 0, reviews: 3) { changed.fulfill() }
        }
        clock.resume(1, at: origin.addingTimeInterval(10))
        await clock.waitForReturn(1)
        XCTAssertEqual(model.counts, .init(lessons: 0, reviews: 0))
        clock.resume(2, at: deadline)
        await fulfillment(of: [changed], timeout: 1)
        withExtendedLifetime(observation) {}
        XCTAssertEqual(clock.sleepCount, 2)
        XCTAssertEqual(second.requestCount, 1)
        model.clearAccountState()
    }

    func testOldSleeperCannotReplaceReactivatedViewsTimer() async {
        let clock = HeldTodayClock(now: origin)
        let repository = HeldSummaryRepository()
        let model = boundModel(clock, repository)
        let first = Task { await model.activate() }
        await repository.waitForRequest(1)
        let deadline = origin.addingTimeInterval(10)
        repository.succeed(1, summary(lessonsAt: deadline))
        await first.value
        await clock.waitForSleep(1)
        model.deactivate()
        let second = Task { await model.activate() }
        await repository.waitForRequest(2)
        await clock.waitForSleep(2)
        repository.succeed(2, summary(lessonsAt: deadline))
        await second.value
        let changed = expectation(description: "reactivated view timer remains authoritative")
        let observation = model.$counts.dropFirst().sink {
            if $0 == .init(lessons: 2, reviews: 0) { changed.fulfill() }
        }
        clock.resume(1, at: deadline.addingTimeInterval(-1))
        await clock.waitForReturn(1)
        XCTAssertEqual(model.counts, .init(lessons: 0, reviews: 0))
        clock.resume(2, at: deadline)
        await fulfillment(of: [changed], timeout: 1)
        withExtendedLifetime(observation) {}
        XCTAssertEqual(clock.sleepCount, 2)
        XCTAssertEqual(repository.requestCount, 2)
        model.clearAccountState()
    }

    func testDepartureRejectsLateFailureAndReactivationStartsNewRead() async {
        let clock = HeldTodayClock(now: origin)
        let repository = HeldSummaryRepository()
        let model = boundModel(clock, repository)
        let first = Task { await model.activate() }
        await repository.waitForRequest(1)
        model.deactivate()
        let second = Task { await model.activate() }
        await repository.waitForRequest(2)
        repository.fail(1, NetworkError.unauthorized)
        await first.value
        XCTAssertEqual(model.state, .loading)
        XCTAssertNil(model.failure)
        repository.succeed(2, summary())
        await second.value
        XCTAssertEqual(model.state, .loaded)
        model.clearAccountState()
    }

    func testCleanupDropsRetainedCountsEvenWhenCredentialRemainsAndScopeCanRebind() async {
        let clock = HeldTodayClock(now: origin)
        let repository = HeldSummaryRepository()
        let model = boundModel(clock, repository)
        let load = Task { await model.activate() }
        await repository.waitForRequest(1)
        repository.succeed(1, summary(lessonsAt: origin))
        await load.value
        // Root invokes this synchronously before credential save/delete. A subsequent
        // credential failure must not restore this cleared transient state.
        model.clearAccountState()
        XCTAssertNil(model.counts)
        XCTAssertNil(model.fetchedAt)
        XCTAssertEqual(model.state, .idle)
        XCTAssertFalse(model.canRefresh)
        model.bind(scopeID: UUID(), repository: repository)
        let rebound = Task { await model.activate() }
        await repository.waitForRequest(2)
        XCTAssertNil(model.counts)
        repository.succeed(2, summary())
        await rebound.value
        XCTAssertEqual(model.counts, .init(lessons: 0, reviews: 0))
        model.clearAccountState()
    }

    func testCallerCancellationDoesNotPublishFailureOrLateCounts() async {
        let clock = HeldTodayClock(now: origin)
        let repository = HeldSummaryRepository()
        let model = boundModel(clock, repository)
        let load = Task { await model.activate() }
        await repository.waitForRequest(1)
        load.cancel()
        repository.succeed(1, summary(lessonsAt: origin))
        await load.value
        XCTAssertNil(model.counts)
        XCTAssertNil(model.failure)
        XCTAssertEqual(model.state, .idle)
        XCTAssertFalse(model.isRefreshing)
        model.clearAccountState()
    }

    func testRetryArithmeticIsBoundedAndUnknownFailureIsRedacted() async {
        let clock = HeldTodayClock(now: origin)
        let repository = HeldSummaryRepository()
        let model = boundModel(clock, repository)
        let load = Task { await model.activate() }
        await repository.waitForRequest(1)
        repository.fail(1, NetworkError.rateLimited(retryAfter: Int.max))
        await load.value
        XCTAssertEqual(model.retryNotBefore, origin.addingTimeInterval(86_400))
        XCTAssertEqual(model.retrySecondsRemaining(at: .distantPast),
                       Int(ceil(origin.addingTimeInterval(86_400).timeIntervalSince(.distantPast))))
        XCTAssertEqual(TodayCountsFailure(error: NSError(domain: "secret-token", code: 1)), .unknown)
        XCTAssertFalse(TodayCountsFailure.unknown.message.contains("secret-token"))
        XCTAssertEqual(TodayCountsFailure(error: NetworkError.unauthorized), .unauthorized)
        XCTAssertEqual(TodayCountsFailure(error: NetworkError.requestBlockedByPolicy), .blocked)
        model.clearAccountState()
        if clock.sleepCount > 0 { clock.resume(1, at: origin) }
    }

    private func boundModel(_ clock: HeldTodayClock, _ repository: HeldSummaryRepository) -> TodayCountsModel {
        let model = TodayCountsModel(clock: clock)
        model.bind(scopeID: UUID(), repository: repository)
        return model
    }

    private func summary(lessonsAt: Date? = nil, reviewsAt: Date? = nil) -> Summary {
        Summary(object: "report", url: "https://api.wanikani.com/v2/summary", dataUpdatedAt: nil,
                data: SummaryData(
                    lessons: lessonsAt.map { [LessonSummary(availableAt: $0, subjectIDs: [1, 2])] } ?? [],
                    reviews: reviewsAt.map { [ReviewSummary(availableAt: $0, subjectIDs: [3, 4, 5])] } ?? [],
                    nextReviewsAt: reviewsAt))
    }
}

/// Test-local continuations deliberately ignore cancellation to exercise stale-result guards.
@MainActor
private final class HeldSummaryRepository: SummaryRepositoryProtocol {
    private(set) var requestCount = 0
    private var requests: [Int: CheckedContinuation<Summary, Error>] = [:]
    private var arrivals: [(Int, CheckedContinuation<Void, Never>)] = []

    func fetchSummary() async throws -> Summary {
        requestCount += 1
        let id = requestCount
        return try await withCheckedThrowingContinuation { continuation in
            requests[id] = continuation
            let ready = arrivals.filter { $0.0 <= requestCount }
            arrivals.removeAll { $0.0 <= requestCount }
            ready.forEach { $0.1.resume() }
        }
    }

    func waitForRequest(_ count: Int) async {
        guard requestCount < count else { return }
        await withCheckedContinuation { arrivals.append((count, $0)) }
    }

    func succeed(_ id: Int, _ summary: Summary) { requests.removeValue(forKey: id)?.resume(returning: summary) }
    func fail(_ id: Int, _ error: Error) { requests.removeValue(forKey: id)?.resume(throwing: error) }
}

@MainActor
private final class HeldTodayClock: TodayCountsClock {
    var now: Date
    var datesOnRead: [Date] = []
    private(set) var sleepCount = 0
    private(set) var deadlines: [Int: Date] = [:]
    private var sleepers: [Int: CheckedContinuation<Void, Error>] = [:]
    private var returned: Set<Int> = []
    private var returnWaiters: [Int: CheckedContinuation<Void, Never>] = [:]
    private var arrivals: [(Int, CheckedContinuation<Void, Never>)] = []

    init(now: Date) { self.now = now }
    func currentDate() -> Date {
        if !datesOnRead.isEmpty { now = datesOnRead.removeFirst() }
        return now
    }
    func sleep(until deadline: Date) async throws {
        sleepCount += 1
        let id = sleepCount
        deadlines[id] = deadline
        try await withCheckedThrowingContinuation { continuation in
            sleepers[id] = continuation
            let ready = arrivals.filter { $0.0 <= sleepCount }
            arrivals.removeAll { $0.0 <= sleepCount }
            ready.forEach { $0.1.resume() }
        }
        // The caller's post-sleep work runs synchronously on this same actor
        // before the resumed test waiter can inspect or advance the clock.
        returned.insert(id)
        returnWaiters.removeValue(forKey: id)?.resume()
    }
    func waitForReturn(_ id: Int) async {
        guard !returned.contains(id) else { return }
        await withCheckedContinuation { returnWaiters[id] = $0 }
    }
    func waitForSleep(_ count: Int) async {
        guard sleepCount < count else { return }
        await withCheckedContinuation { arrivals.append((count, $0)) }
    }
    func resume(_ id: Int, at date: Date) {
        now = date
        sleepers.removeValue(forKey: id)?.resume()
    }
}
