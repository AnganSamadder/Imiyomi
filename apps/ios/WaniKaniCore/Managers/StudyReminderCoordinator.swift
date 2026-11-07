import Combine
import CryptoKit
import Foundation

/// One root-owned scheduler. Notification identity includes an operation UUID so
/// late cancellation can remove an old request without touching its replacement.
@MainActor
public final class StudyReminderCoordinator: ObservableObject {
    @Published public private(set) var status = StudyReminderStatus(.waitingForRefresh)
    private let center: any StudyReminderCenter
    private let account: () -> StudyReminderAccount?
    private let preferences: () async throws -> StudyReminderPreferences
    private let now: () -> Date
    private let calendar: () -> Calendar
    private var admitted: StudyReminderAccount?
    private var input: (account: StudyReminderAccount, value: StudyReminderInput)?
    private var suppressed: StudyReminderAccount?
    private var operation = UUID()
    private var activeIDs: Set<String> = []
    private var cleanupTask: Task<Void, Never>?
    private var expiryTask: Task<Void, Never>?
    private struct LessonAnchor {
        let account: StudyReminderAccount
        let configuration: StudyReminderConfiguration
        let calendar: String
        let date: Date
    }
    private var lessonAnchor: LessonAnchor?

    public init(center: any StudyReminderCenter, account: @escaping () -> StudyReminderAccount?,
                preferences: @escaping () async throws -> StudyReminderPreferences,
                now: @escaping () -> Date = { Date() },
                calendar: @escaping () -> Calendar = { .current }) {
        self.center = center
        self.account = account
        self.preferences = preferences
        self.now = now
        self.calendar = calendar
    }

    public convenience init(center: any StudyReminderCenter, account: @escaping () -> StudyReminderAccount?,
                            preference: @escaping () async throws -> Bool,
                            now: @escaping () -> Date = { Date() }, calendar: @escaping () -> Calendar = { .current }) {
        self.init(center: center, account: account,
            preferences: { StudyReminderPreferences(enabled: try await preference()) }, now: now, calendar: calendar)
    }

    deinit { cleanupTask?.cancel(); expiryTask?.cancel() }

    public func activateVerifiedAccount() {
        let current = account()
        if lessonAnchor?.account != current { lessonAnchor = nil }
        if !sameOwner(suppressed, current) { suppressed = nil }
        admitted = current
        input = nil
        cancel(.waitingForRefresh)
    }

    public func suspend() {
        if lessonAnchor?.account != account() { lessonAnchor = nil }
        admitted = nil
        input = nil
        cancel(.stale)
    }

    public func invalidateAccount() {
        lessonAnchor = nil
        suppressed = nil
        suspend()
    }

    public func invalidateStudyData() {
        lessonAnchor = nil
        input = nil
        cancel(.stale)
    }

    /// Suppress before an explicit disable write, including failed or held saves.
    public var currentAccount: StudyReminderAccount? { account() }

    public func beginDisable(for owner: StudyReminderAccount) {
        guard sameOwner(owner, account()) else { return }
        suppressed = account()
        lessonAnchor = nil
        cancel(.disabled)
    }

    public func preferenceDidCommit(enabled: Bool, for owner: StudyReminderAccount) async {
        guard sameOwner(owner, account()) else { return }
        if enabled { suppressed = nil }
        await refresh()
    }

    public func update(_ value: StudyReminderInput, for producer: StudyReminderAccount) async {
        // An obsolete producer cannot relabel its data or disturb its replacement.
        guard producer == account(), producer == admitted else { return }
        input = (producer, value)
        if value.lessonCount <= 0, inputIsFresh(for: producer) { lessonAnchor = nil }
        await refresh()
    }

    public func refresh() async {
        cleanupTask?.cancel()
        let attempt = replaceOperation()
        let owner = admitted
        status = StudyReminderStatus(.scheduling)
        await removeObsoleteRequests()
        guard checkCleanup(attempt) else { return }
        var badgeIssue: StudyReminderStatus.Issue?
        do { try await center.clearBadge() } catch { badgeIssue = .badgeResetFailed }
        guard checkCleanup(attempt) else { return }
        guard let owner, valid(owner) else {
            lessonAnchor = nil
            status = StudyReminderStatus(.stale, issue: badgeIssue)
            return
        }
        guard let saved = await schedulingPreferences(attempt, owner: owner, badgeIssue: badgeIssue) else { return }
        let permission = await center.permission()
        guard check(attempt, owner: owner) else { return }
        guard permission == .allowed else {
            status = StudyReminderStatus(permission == .denied ? .permissionDenied : .permissionNotRequested,
                issue: badgeIssue)
            return
        }
        guard inputIsFresh(for: owner) else {
            status = StudyReminderStatus(.waitingForRefresh, issue: badgeIssue)
            return
        }
        guard let input else { return }
        let digest = SHA256.hash(data: Data(owner.scope.utf8)).map { String(format: "%02x", $0) }.joined()
        let prefix = "wanikani.study.v1.\(digest).\(owner.revision).\(attempt.uuidString)"
        let prepared: (plan: StudyReminderPlan, anchor: LessonAnchor?)
        do { prepared = try preparePlan(input.value, owner: owner, saved: saved, prefix: prefix) } catch {
            status = StudyReminderStatus(.failed, issue: .preferencesUnavailable)
            return
        }
        let plan = prepared.plan
        let plans = plan.requests.filter { item in owner.expiresAt.map { item.date < $0 } ?? true }
        guard !plans.isEmpty else {
            let reason: StudyReminderNoPlanReason? = plan.requests.isEmpty
                ? plan.noPlanReason : .accessExpiresBeforePlan
            status = StudyReminderStatus(.empty, issue: badgeIssue, noPlanReason: reason)
            return
        }
        await schedule(plans, attempt: attempt, owner: owner, badgeIssue: badgeIssue)
        guard operation == attempt, !Task.isCancelled, valid(owner) else { return }
        if status.requests.contains(where: { $0.kind == .lesson }) { lessonAnchor = prepared.anchor }
    }

    private func preparePlan(_ input: StudyReminderInput, owner: StudyReminderAccount,
                             saved: StudyReminderPreferences, prefix: String) throws
        -> (plan: StudyReminderPlan, anchor: LessonAnchor?) {
        let currentCalendar = calendar()
        let identity = "\(currentCalendar.identifier)|\(currentCalendar.timeZone.identifier)"
        retireChangedAnchor(owner: owner, configuration: saved.configuration, calendarIdentity: identity)
        if input.lessonCount <= 0 { lessonAnchor = nil }
        let plan = try StudyReminderPlanning.plan(input: input, configuration: saved.configuration,
            prefix: prefix, now: now(), calendar: currentCalendar, retainedLessonDate: lessonAnchor?.date)
        let anchor = plan.requests.first(where: { $0.kind == .lesson }).map {
            LessonAnchor(account: owner, configuration: saved.configuration, calendar: identity, date: $0.date)
        }
        return (plan, anchor)
    }

    private func retireChangedAnchor(owner: StudyReminderAccount, configuration: StudyReminderConfiguration,
                                     calendarIdentity: String) {
        if let anchor = lessonAnchor,
           anchor.account != owner || anchor.configuration != configuration || anchor.calendar != calendarIdentity {
            lessonAnchor = nil
        }
    }

    private func schedulingPreferences(_ attempt: UUID, owner: StudyReminderAccount,
                                       badgeIssue: StudyReminderStatus.Issue?) async -> StudyReminderPreferences? {
        let saved: StudyReminderPreferences
        do {
            saved = try await preferences()
            try saved.configuration.validate()
        } catch {
            guard check(attempt, owner: owner) else { return nil }
            status = StudyReminderStatus(.failed, issue: .preferencesUnavailable)
            return nil
        }
        guard check(attempt, owner: owner) else { return nil }
        let currentCalendar = calendar()
        retireChangedAnchor(owner: owner, configuration: saved.configuration,
            calendarIdentity: "\(currentCalendar.identifier)|\(currentCalendar.timeZone.identifier)")
        guard saved.enabled, !sameOwner(suppressed, owner) else {
            lessonAnchor = nil
            status = StudyReminderStatus(.disabled, issue: badgeIssue)
            return nil
        }
        return saved
    }

    private func schedule(_ plans: [StudyReminderRequest], attempt: UUID, owner: StudyReminderAccount,
                          badgeIssue: StudyReminderStatus.Issue?) async {
        var accepted: [StudyReminderRequest] = []
        var issue = badgeIssue
        activeIDs = Set(plans.map(\.id))
        for plan in plans {
            guard checkScheduling(attempt, owner: owner) else { return }
            do {
                try await center.add(plan, calendar: calendar())
                accepted.append(plan)
            } catch { issue = .schedulingFailed }
            guard checkScheduling(attempt, owner: owner) else {
                center.removePending([plan.id])
                center.removeDelivered([plan.id])
                return
            }
        }
        let pending = Set(await center.pendingIdentifiers())
        guard checkScheduling(attempt, owner: owner) else { return }
        let finalPermission = await center.permission()
        guard checkScheduling(attempt, owner: owner) else { return }
        guard finalPermission == .allowed else {
            replaceOperation()
            status = StudyReminderStatus(finalPermission == .denied ? .permissionDenied : .permissionNotRequested)
            return
        }
        let verified = accepted.filter { pending.contains($0.id) }
        if verified.count != accepted.count { issue = .pendingReadbackFailed }
        status = StudyReminderStatus(issue == nil ? .scheduled : .failed, requests: verified, issue: issue)
        scheduleExpiry(owner: owner, attempt: attempt)
    }

    private func inputIsFresh(for owner: StudyReminderAccount) -> Bool {
        guard let input, input.account == owner else { return false }
        let age = now().timeIntervalSince(input.value.observedAt)
        return age >= 0 && age < 86_400
    }

    private func checkCleanup(_ attempt: UUID) -> Bool {
        guard operation == attempt else { return false }
        guard !Task.isCancelled else { cancel(.stale); return false }
        return true
    }

    private func checkScheduling(_ attempt: UUID, owner: StudyReminderAccount) -> Bool {
        guard check(attempt, owner: owner) else { return false }
        guard inputIsFresh(for: owner) else { cancel(.waitingForRefresh); return false }
        return true
    }

    private func valid(_ owner: StudyReminderAccount) -> Bool {
        owner == account() && owner == admitted && owner.canSchedule && !owner.scope.isEmpty && owner.revision >= 0
            && (owner.expiresAt.map { now() < $0 } ?? true)
    }

    private func sameOwner(_ lhs: StudyReminderAccount?, _ rhs: StudyReminderAccount?) -> Bool {
        guard let lhs, let rhs else { return false }
        return lhs.scope == rhs.scope && lhs.revision == rhs.revision
    }

    private func check(_ attempt: UUID, owner: StudyReminderAccount) -> Bool {
        guard operation == attempt else { return false }
        guard valid(owner) else {
            lessonAnchor = nil
            cancel(.stale)
            return false
        }
        guard !Task.isCancelled else { cancel(.stale); return false }
        return true
    }

    @discardableResult
    private func replaceOperation() -> UUID {
        expiryTask?.cancel()
        expiryTask = nil
        center.removePending(Array(activeIDs))
        center.removeDelivered(Array(activeIDs))
        activeIDs = []
        operation = UUID()
        return operation
    }

    private func cancel(_ phase: StudyReminderStatus.Phase) {
        cleanupTask?.cancel()
        let attempt = replaceOperation()
        status = StudyReminderStatus(phase)
        cleanupTask = Task { @MainActor [weak self] in
            guard let self else { return }
            await self.removeObsoleteRequests()
            do { try await self.center.clearBadge() } catch {
                if self.operation == attempt {
                    self.status = StudyReminderStatus(phase, issue: .badgeResetFailed)
                }
            }
        }
    }

    private func removeObsoleteRequests() async {
        let pending = await center.pendingIdentifiers()
        center.removePending(pending.filter { StudyReminderPlanning.owns($0) && !activeIDs.contains($0) })
        let delivered = await center.deliveredIdentifiers()
        center.removeDelivered(delivered.filter { StudyReminderPlanning.owns($0) && !activeIDs.contains($0) })
    }

    private func scheduleExpiry(owner: StudyReminderAccount, attempt: UUID) {
        guard let date = owner.expiresAt else { return }
        let delay = max(0, date.timeIntervalSince(now()))
        expiryTask = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .seconds(delay)) } catch { return }
            guard let self, self.operation == attempt else { return }
            self.cancel(.stale)
        }
    }
}
