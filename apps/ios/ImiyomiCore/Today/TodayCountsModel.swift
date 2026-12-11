import Combine
import Foundation

@MainActor
public final class TodayCountsModel: ObservableObject {
    public enum State: Equatable { case idle, loading, loaded, failed }
    public struct Counts: Equatable, Sendable {
        public let lessons: Int
        public let reviews: Int
        public init(lessons: Int, reviews: Int) { self.lessons = lessons; self.reviews = reviews }
    }

    @Published public private(set) var state: State = .idle
    @Published public private(set) var counts: Counts?
    @Published public private(set) var failure: TodayCountsFailure?
    @Published public private(set) var fetchedAt: Date?
    @Published public private(set) var isRefreshing = false
    @Published public private(set) var retryNotBefore: Date?
    @Published public private(set) var isActive = false

    private let clock: any TodayCountsClock
    private var scopeID: UUID?
    private var repository: (any SummaryRepositoryProtocol)?
    private var summary: Summary?
    private var lifecycleID = UUID()
    private var requestID: UUID?
    private var timerID: UUID?
    private var timerDeadline: Date?
    private var requestTask: Task<Summary, Error>?
    private var timerTask: Task<Void, Never>?

    public init(clock: any TodayCountsClock) { self.clock = clock }

    /// Each root-issued scope owns one credential-bound repository. Binding clears
    /// any previous scope, even if the root deliberately reuses the same identity.
    public func bind(scopeID: UUID, repository: any SummaryRepositoryProtocol) {
        clearAccountState()
        self.scopeID = scopeID
        self.repository = repository
    }

    public var canRefresh: Bool {
        isActive && state != .loading && !isRefreshing && retryNotBefore == nil
    }

    public func activate() async {
        guard !isActive, scopeID != nil, repository != nil else { return }
        lifecycleID = UUID()
        isActive = true
        clockChanged()
        await refresh()
    }

    /// Call on foreground activation when this screen is already active.
    public func foreground() async {
        guard isActive else { return }
        clockChanged()
        await refresh()
    }

    public func clockChanged() {
        guard isActive else { return }
        recalculate(at: clock.currentDate())
        scheduleWake(force: true)
    }

    public func deactivate() {
        lifecycleID = UUID()
        requestID = nil
        timerID = nil
        timerDeadline = nil
        requestTask?.cancel()
        timerTask?.cancel()
        requestTask = nil
        timerTask = nil
        isActive = false
        isRefreshing = false
        state = summary == nil ? .idle : .loaded
    }

    /// Root SessionClearing calls this before credential save/delete. Subsequent
    /// credential failure does not restore this account's transient data or tasks.
    public func clearAccountState() {
        deactivate()
        scopeID = nil
        repository = nil
        summary = nil
        counts = nil
        fetchedAt = nil
        failure = nil
        retryNotBefore = nil
        state = .idle
    }

    public func refresh() async {
        guard !Task.isCancelled, isActive, requestTask == nil, let scope = scopeID, let repository else { return }
        recalculate(at: clock.currentDate())
        guard retryNotBefore == nil else { scheduleWake(); return }
        let identity = UUID()
        let lifecycle = lifecycleID
        requestID = identity
        failure = nil
        state = summary == nil ? .loading : .loaded
        isRefreshing = summary != nil
        // The repository is bound before suspension and never reads a changing
        // account token. This owned worker can be cancelled synchronously by root.
        let task = Task { try await repository.fetchSummary() }
        requestTask = task
        do {
            let result = try await withTaskCancellationHandler {
                try await task.value
            } onCancel: {
                task.cancel()
            }
            guard ownsRequest(identity, scope: scope, lifecycle: lifecycle) else { return }
            guard !Task.isCancelled, !task.isCancelled else { finishCancelledRead(); return }
            let now = clock.currentDate()
            summary = result
            fetchedAt = now
            retryNotBefore = nil
            recalculate(at: now)
            state = .loaded
        } catch {
            guard ownsRequest(identity, scope: scope, lifecycle: lifecycle) else { return }
            guard !(error is CancellationError), !Task.isCancelled, !task.isCancelled else {
                finishCancelledRead()
                return
            }
            failure = TodayCountsFailure(error: error)
            if case let NetworkError.rateLimited(seconds) = error, seconds > 0 {
                // Same bounded arithmetic as the frozen authentication retry gate.
                retryNotBefore = clock.currentDate().addingTimeInterval(TimeInterval(min(seconds, 86_400)))
            }
            state = summary == nil ? .failed : .loaded
        }
        requestID = nil
        requestTask = nil
        isRefreshing = false
        scheduleWake()
    }

    public func retrySecondsRemaining(at date: Date) -> Int? {
        guard let retryNotBefore else { return nil }
        let remaining = retryNotBefore.timeIntervalSince(date)
        guard remaining > 0 else { return nil }
        let rounded = ceil(remaining)
        guard rounded < Double(Int.max) else { return Int.max }
        return max(1, Int(rounded))
    }

    private func ownsRequest(_ id: UUID, scope: UUID, lifecycle: UUID) -> Bool {
        isActive && scopeID == scope && lifecycleID == lifecycle && requestID == id
    }

    private func finishCancelledRead() {
        requestID = nil
        requestTask = nil
        isRefreshing = false
        state = summary == nil ? .idle : .loaded
        scheduleWake()
    }

    private func recalculate(at now: Date) {
        if let retryNotBefore, now >= retryNotBefore { self.retryNotBefore = nil }
        guard let summary else { return }
        let forecast = DashboardForecast(summary: summary.data, now: now)
        let updated = Counts(lessons: forecast.availableLessonsCount, reviews: forecast.availableReviewsCount)
        if counts != updated { counts = updated }
    }

    private func scheduleWake(force: Bool = false) {
        guard isActive, let scope = scopeID else { return }
        let now = clock.currentDate()
        // State and deadline selection must share this snapshot. A clock tick
        // since the caller's calculation must not remove an unprocessed boundary.
        recalculate(at: now)
        let availability = (summary?.data.lessons.map(\.availableAt) ?? [])
            + (summary?.data.reviews.map(\.availableAt) ?? [])
        let deadlines = availability + [retryNotBefore].compactMap { $0 }
        let deadline = deadlines.filter({ $0 > now }).min()
        if !force, timerTask != nil, deadline == timerDeadline { return }
        timerID = nil
        timerDeadline = nil
        timerTask?.cancel()
        timerTask = nil
        guard let deadline else { return }
        let identity = UUID()
        let lifecycle = lifecycleID
        timerID = identity
        timerDeadline = deadline
        let clock = clock
        timerTask = Task { [weak self] in
            guard !Task.isCancelled else { return }
            do { try await clock.sleep(until: deadline) } catch { return }
            guard !Task.isCancelled, let self,
                  self.isActive, self.scopeID == scope,
                  self.lifecycleID == lifecycle, self.timerID == identity else { return }
            self.timerTask = nil
            self.timerID = nil
            self.timerDeadline = nil
            self.recalculate(at: clock.currentDate())
            self.scheduleWake()
        }
    }
}
