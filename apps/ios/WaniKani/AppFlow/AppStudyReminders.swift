import Foundation
import WaniKaniCore

/// Shared by the root, Today and Settings. A feature captures its producer owner
/// when it is constructed; it cannot submit old data under a replacement account.
@MainActor
final class AppStudyReminders {
    let coordinator: StudyReminderCoordinator
    private let account: () -> StudyReminderAccount?
    private let verify: (StudyReminderAccount) async throws -> Void
    private var ready = false
    private var admittedOwner: StudyReminderAccount?
    private(set) var studyRevision: UInt = 0
    private var generation = UUID()
    private var refreshTask: Task<Void, Never>?
    private var studyTask: Task<Void, Never>?
    private var lastInput: (StudyReminderAccount, StudyReminderInput)?
    private var refreshDashboard: (() async -> Void)?

    init(center: any StudyReminderCenter, account: @escaping () -> StudyReminderAccount?,
         preferences: @escaping () async throws -> StudyReminderPreferences,
         verify: @escaping (StudyReminderAccount) async throws -> Void,
         now: @escaping () -> Date = { Date() }, calendar: @escaping () -> Calendar = { .current }) {
        self.account = account
        self.verify = verify
        coordinator = StudyReminderCoordinator(center: center, account: account, preferences: preferences,
            now: now, calendar: calendar)
    }

    convenience init(center: any StudyReminderCenter, account: @escaping () -> StudyReminderAccount?,
                     preference: @escaping () async throws -> Bool,
                     verify: @escaping (StudyReminderAccount) async throws -> Void,
                     now: @escaping () -> Date = { Date() }, calendar: @escaping () -> Calendar = { .current }) {
        self.init(center: center, account: account,
            preferences: { StudyReminderPreferences(enabled: try await preference()) }, verify: verify,
            now: now, calendar: calendar)
    }

    deinit { refreshTask?.cancel(); studyTask?.cancel() }

    var currentAccount: StudyReminderAccount? { account() }

    func suspend() {
        ready = false
        admittedOwner = nil
        studyRevision += 1
        generation = UUID()
        refreshTask?.cancel()
        refreshTask = nil
        studyTask?.cancel()
        studyTask = nil
        lastInput = nil
        coordinator.suspend()
    }

    func invalidateAccount() {
        suspend()
        refreshDashboard = nil
        coordinator.invalidateAccount()
    }

    func bootstrapSucceeded() async {
        admittedOwner = account()
        ready = admittedOwner != nil
        coordinator.activateVerifiedAccount()
        await coordinator.refresh()
    }

    func makeScheduler() -> (any DashboardNotificationScheduling)? {
        guard let owner = account() else { return nil }
        return AccountDashboardReminderScheduler(runtime: self, owner: owner)
    }

    func registerDashboard(_ model: DashboardHomeViewModel) {
        let owner = account()
        refreshDashboard = { [weak self, weak model] in
            guard let self, self.ready, self.account() == owner else { return }
            await model?.refreshAfterConfirmedStudy()
        }
    }

    func update(_ value: StudyReminderInput, for owner: StudyReminderAccount, revision: UInt? = nil) async {
        guard ready, !Task.isCancelled, owner == admittedOwner, owner == account(),
              revision == nil || revision == studyRevision else { return }
        lastInput = (owner, value)
        await coordinator.update(value, for: owner)
    }

    /// This verification performs only an account GET, never sync/review posting.
    func foreground() async {
        if let refreshTask { await refreshTask.value; return }
        guard ready, let owner = admittedOwner, account() == owner else { suspend(); return }
        let attempt = generation
        coordinator.suspend()
        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                try await self.verify(owner)
                try Task.checkCancellation()
                guard self.generation == attempt, self.ready, self.account() == owner else { return }
                self.coordinator.activateVerifiedAccount()
                if let (producer, value) = self.lastInput, producer == owner {
                    await self.coordinator.update(value, for: producer)
                } else {
                    await self.coordinator.refresh()
                }
            } catch {
                guard self.generation == attempt else { return }
                self.lastInput = nil
                self.coordinator.suspend()
            }
        }
        refreshTask = task
        await task.value
        if generation == attempt { refreshTask = nil }
    }

    func observeConfirmedStudy(in model: ReviewSessionViewModel) {
        guard let owner = account() else { return }
        model.onConfirmedStudyChange = { [weak self] in self?.studyDidConverge(for: owner) }
    }

    func observeConfirmedStudy(in model: LessonSessionViewModel) {
        guard let owner = account() else { return }
        model.onConfirmedStudyChange = { [weak self] in self?.studyDidConverge(for: owner) }
    }

    func studyDidConverge(for owner: StudyReminderAccount) {
        guard ready, account() == owner, admittedOwner == owner else { return }
        studyRevision += 1
        lastInput = nil
        coordinator.invalidateStudyData()
        studyTask?.cancel()
        let revision = studyRevision
        let attempt = generation
        studyTask = Task { @MainActor [weak self] in
            guard let self else { return }
            await self.refreshDashboard?()
            if self.generation == attempt, self.studyRevision == revision { self.studyTask = nil }
        }
    }
}

@MainActor
private final class AccountDashboardReminderScheduler: DashboardNotificationScheduling {
    private weak var runtime: AppStudyReminders?
    private let owner: StudyReminderAccount

    init(runtime: AppStudyReminders, owner: StudyReminderAccount) {
        self.runtime = runtime
        self.owner = owner
    }

    func captureStudyRevision() -> UInt { runtime?.studyRevision ?? 0 }

    func reconcile(_ value: DashboardNotificationReconciliation) async {
        await runtime?.update(StudyReminderInput(lessonCount: value.availableLessonsCount,
            nextReviewAt: value.nextReviewsAt, reviewCount: value.reviewCountAtNextAvailability,
            observedAt: value.observedAt,
            reviewAvailability: value.reviewAvailability.isEmpty ? nil : value.reviewAvailability),
            for: owner, revision: value.studyRevision)
    }
}

#if DEBUG
/// Notification transport stays entirely in memory in a fixture process.
@MainActor
final class FixtureStudyReminderCenter: StudyReminderCenter {
    private let permissionManager: any NotificationPermissionManaging
    private(set) var pending: [String: StudyReminderRequest] = [:]

    init(permission: any NotificationPermissionManaging) { permissionManager = permission }
    func permission() async -> StudyReminderPermission {
        switch await permissionManager.currentState() {
        case .authorized: .allowed
        case .denied: .denied
        case .notRequested: .notRequested
        }
    }
    func add(_ request: StudyReminderRequest, calendar: Calendar) async throws { pending[request.id] = request }
    func pendingIdentifiers() async -> [String] { Array(pending.keys) }
    func deliveredIdentifiers() async -> [String] { [] }
    func removePending(_ identifiers: [String]) { for id in identifiers { pending.removeValue(forKey: id) } }
    func removeDelivered(_ identifiers: [String]) {}
    func clearBadge() async throws {}
}
#endif
