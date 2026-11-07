import Combine
import Foundation
import WaniKaniCore

@MainActor
final class OfflineReferenceBrowserModel: ObservableObject {
    enum State: Equatable, Sendable {
        case idle, opening, ready
        case unavailable(OfflineReferenceBrowserFailure)
    }
    private struct IncomingNavigation {
        let identity: Identity
        let state: SubjectNavigationRestorationState
        let intent: SubjectNavigationIntent
    }

    private struct RestoredSearch {
        let model: SubjectSearchViewModel
        let subjectID: Int?
        let family: SubjectNavigationFamily?
    }

    private struct Identity: Equatable {
        let scope: String
        let revision: Int
    }

    @Published private(set) var state: State = .idle
    @Published private(set) var receipt: OfflineReferenceReceipt?
    @Published private(set) var allowsLegacyPreview = false
    @Published private(set) var search: SubjectSearchViewModel?
    @Published var path: [Int] = []
    @Published var navigationMessage: String?
    @Published private(set) var relatedSnapshots: [Int: SubjectSnapshot] = [:]
    private var snapshots: [Int: SubjectSnapshot] = [:]
    private var reader: (any OfflineReferenceReading)?
    private var request = UUID()
    private var owner: Identity?
    private var retainedRecovery: OfflineReferenceBrowserRecovery?
    private var navigationActivation: SubjectNavigationActivation?
    private var expirationTask: Task<Void, Never>?
    private var navigationTask: Task<Void, Never>?
    private var navigationObservation: AnyCancellable?
    private var incomingNavigation: IncomingNavigation?
    private var acceptsIncomingNavigation = false
    private let now: @Sendable () -> Date
    private let expirationWait: @Sendable (TimeInterval) async throws -> Void
    private let access: OfflineReferenceBrowserAccess
    private let scope: () -> String?
    private let revision: () -> Int
    private let navigation: SubjectNavigationRestorationCoordinator

    init(
        access: OfflineReferenceBrowserAccess,
        accountScope: @escaping () -> String?, accountRevision: @escaping () -> Int,
        navigation: SubjectNavigationRestorationCoordinator,
        now: @escaping @Sendable () -> Date = { Date() },
        expirationWait: @escaping @Sendable (TimeInterval) async throws -> Void = {
            try await Task.sleep(for: .seconds($0))
        }
    ) {
        self.access = access
        scope = accountScope
        revision = accountRevision
        self.navigation = navigation
        self.now = now
        self.expirationWait = expirationWait
        navigationObservation = navigation.$receivedIntentRevision.dropFirst().sink { [weak self] _ in
            self?.receiveNavigation()
        }
    }

    deinit { expirationTask?.cancel(); navigationTask?.cancel() }

    private var currentIdentity: Identity? {
        guard let scope = scope(), !scope.isEmpty else { return nil }
        return Identity(scope: scope, revision: revision())
    }

    func open() async {
        guard let captured = currentIdentity else {
            invalidateAccount()
            state = .unavailable(.retired)
            return
        }
        acceptsIncomingNavigation = true
        if owner == captured, reader != nil, state == .ready {
            await revalidate()
            return
        }
        if owner != captured { retainedRecovery = nil }
        suspend()
        owner = captured
        state = .opening
        let attempt = request
        do {
            try access.validate(receipt)
            let opened = try await access.open()
            try check(attempt, owner: captured)
            try access.validate(opened.receipt)
            reader = opened
            receipt = opened.receipt
            navigationActivation = navigation.activate(accountScope: captured.scope)
            let restoration = restoreSearch(reader: opened, attempt: attempt, owner: captured)
            let model = restoration.model
            search = model
            state = .ready
            scheduleExpiration(attempt: attempt, owner: captured)
            await model.resumeRecoveredSearchIfNeeded()
            try check(attempt, owner: captured)
            if let id = restoration.subjectID {
                await select(id: id, expectedFamily: restoration.family)
            } else if navigation.state?.presentedSubject != nil {
                navigationMessage =
                    "This link cannot be resolved from the saved reference. Search for its name instead."
            }
        } catch {
            if !(error is CancellationError) { fail(error, attempt: attempt, owner: captured) }
        }
    }

    func revalidate() async {
        guard let owner, reader != nil || allowsLegacyPreview else { return }
        let attempt = request
        do {
            try check(attempt, owner: owner)
            if let reader { try await reader.validateAccess(at: now()) }
            try check(attempt, owner: owner)
        } catch {
            if !(error is CancellationError) { fail(error, attempt: attempt, owner: owner) }
        }
    }

    func submit() async {
        guard let search, let owner else { return }
        let attempt = request
        path = []
        snapshots = [:]
        await search.submitCurrentQuery()
        guard request == attempt, currentIdentity == owner, state == .ready else { return }
        persistNavigation()
    }

    func select(id: Int, expectedFamily: SubjectNavigationFamily? = nil) async {
        guard let reader, let owner else { return }
        let attempt = request
        do {
            try check(attempt, owner: owner)
            let subject = try await reader.subject(id: id, at: now())
            try check(attempt, owner: owner)
            guard let subject else {
                navigationMessage = "This subject was not downloaded in the saved reference."
                pathDidChange()
                return
            }
            let family = subject.object == "kana_vocabulary" ? "vocabulary" : subject.object
            guard expectedFamily == nil || expectedFamily?.rawValue == family else {
                navigationMessage = "This link does not match the saved subject type. Search for its name instead."
                return
            }
            let relatedIDs = Array(
                Set(
                    subject.componentSubjectIDs + subject.amalgamationSubjectIDs
                        + subject.visuallySimilarSubjectIDs)
            ).sorted()
            let related = try await reader.subjects(ids: relatedIDs, at: now())
            try check(attempt, owner: owner)
            relatedSnapshots.merge(Dictionary(uniqueKeysWithValues: related.map { ($0.id, $0) })) { _, latest in latest
            }
            snapshots[id] = subject
            if path.last != id { path.append(id) }
            persistNavigation()
        } catch {
            if !(error is CancellationError) { fail(error, attempt: attempt, owner: owner) }
        }
    }

    func snapshot(id: Int) -> SubjectSnapshot? { snapshots[id] }

    func pathDidChange() {
        guard owner == currentIdentity, state == .ready else { return }
        persistNavigation()
    }

    func suspend() {
        expirationTask?.cancel()
        expirationTask = nil
        request = UUID()
        reader = nil
        receipt = nil
        allowsLegacyPreview = false
        search = nil
        snapshots = [:]
        relatedSnapshots = [:]
        path = []
        navigationMessage = nil
        navigationActivation = nil
        state = .idle
    }

    /// Keep unconsumed links while verified bootstrap replaces the online UI.
    /// A successful bootstrap ends this ownership before online navigation resumes.
    func prepareForBootstrap() { acceptsIncomingNavigation = true }

    func leaveCachedMode() {
        acceptsIncomingNavigation = false
        incomingNavigation = nil
        navigationTask?.cancel()
        navigationTask = nil
        suspend()
    }

    func invalidateAccount() {
        if owner?.scope == navigation.activeAccountScope { navigation.suspendActiveAccount() }
        suspend()
        owner = nil
        retainedRecovery = nil
        incomingNavigation = nil
        acceptsIncomingNavigation = false
        navigationTask?.cancel()
        navigationTask = nil
    }

}

extension OfflineReferenceBrowserModel {
    private func receiveNavigation() {
        guard acceptsIncomingNavigation, let identity = currentIdentity,
            navigation.activeAccountScope == identity.scope,
            let routeState = navigation.state, let intent = navigation.lastReceivedIntent else { return }
        incomingNavigation = IncomingNavigation(identity: identity, state: routeState, intent: intent)
        guard state == .ready else { return }
        suspend()
        navigationTask?.cancel()
        navigationTask = Task { @MainActor [weak self] in await self?.open() }
    }

    private func restoreSearch(
        reader: any OfflineReferenceReading, attempt: UUID, owner: Identity
    ) -> RestoredSearch {
        let preferredQuery: String?
        if case .search(let query) = navigation.state?.root { preferredQuery = query } else { preferredQuery = nil }
        let stored = access.loadRecovery(preferredQuery)
        let candidate: OfflineReferenceBrowserRecovery?
        if let retained = retainedRecovery, let stored {
            let changedOnline = stored.onlineQueryAtSave != retained.onlineQueryAtSave
            let navigationOwnsQuery =
                preferredQuery != nil && preferredQuery != retained.submittedQuery
                && stored.submittedQuery == preferredQuery
            candidate = changedOnline || navigationOwnsQuery ? stored : retained
        } else {
            candidate = retainedRecovery ?? stored
        }
        let incoming = incomingNavigation.flatMap {
            $0.identity == owner && $0.state == navigation.state ? $0 : nil
        }
        incomingNavigation = nil
        let recovery: OfflineReferenceBrowserRecovery?
        if case .search(let query) = incoming?.intent {
            recovery = OfflineReferenceBrowserRecovery(query: query, submittedQuery: query, selectedSubjectID: nil,
                onlineQueryAtSave: stored?.onlineQueryAtSave)
        } else { recovery = candidate?.version == 1 ? candidate : nil }
        retainedRecovery = recovery
        let query = recovery?.query ?? preferredQuery ?? ""
        let submitted = recovery?.submittedQuery ?? preferredQuery ?? ""
        let repository = OfflineReferenceSearchRepository(
            reader: reader,
            check: { [weak self] in
                guard let self else { throw OfflineReferenceError.accountChanged }
                try self.check(attempt, owner: owner)
            }, failed: { [weak self] error in self?.fail(error, attempt: attempt, owner: owner) }, now: now)
        let snapshot = SubjectSearchRecoverySnapshot(
            query: query, submittedQuery: submitted,
            failure: nil, retryAt: nil, completedState: submitted.isEmpty ? nil : .loaded,
            draftPreservesSubmittedOwner: query != submitted ? true : nil)
        let model = SubjectSearchViewModel(repository: repository, recoverySnapshot: snapshot) { [weak self] value in
            self?.retain(value, attempt: attempt, owner: owner)
        }
        let selected: Int?
        if let state = navigation.state {
            if case .id(let id) = state.presentedSubject?.identifier { selected = id } else { selected = nil }
        } else {
            selected = recovery?.selectedSubjectID
        }
        return RestoredSearch(model: model, subjectID: selected, family: navigation.state?.presentedSubject?.family)
    }

    private func scheduleExpiration(attempt: UUID, owner: Identity) {
        expirationTask?.cancel()
        guard let end = receipt?.evidence.access.expiresAt else { return }
        let delay = min(86_400, max(0, end.timeIntervalSince(now())))
        let wait = expirationWait
        expirationTask = Task { @MainActor [weak self] in
            do { try await wait(delay) } catch { return }
            guard let self, self.request == attempt, self.owner == owner, self.state == .ready else { return }
            if self.now() >= end {
                self.fail(OfflineReferenceError.expired, attempt: attempt, owner: owner)
            } else {
                await self.revalidate()
                guard self.state == .ready else { return }
                self.scheduleExpiration(attempt: attempt, owner: owner)
            }
        }
    }

    private func check(_ attempt: UUID, owner: Identity) throws {
        try Task.checkCancellation()
        guard request == attempt, currentIdentity == owner else { throw OfflineReferenceError.accountChanged }
        try access.validate(receipt)
    }

    private func fail(_ error: Error, attempt: UUID, owner: Identity) {
        guard request == attempt, self.owner == owner else { return }
        var failure = OfflineReferenceBrowserFailure(error)
        var legacyAllowed = false
        if failure == .notDownloaded {
            if receipt != nil {
                failure = .verificationRequired
            } else {
                do {
                    try access.validate(nil)
                    legacyAllowed = true
                } catch { failure = OfflineReferenceBrowserFailure(error) }
            }
        }
        suspend()
        allowsLegacyPreview = legacyAllowed
        state = .unavailable(failure)
    }

    private func retain(_ snapshot: SubjectSearchRecoverySnapshot?, attempt: UUID, owner: Identity) {
        guard request == attempt, currentIdentity == owner else { return }
        let recovery = OfflineReferenceBrowserRecovery(
            query: snapshot?.query ?? "", submittedQuery: snapshot?.submittedQuery ?? "", selectedSubjectID: path.last,
            onlineQueryAtSave: retainedRecovery?.onlineQueryAtSave
        )
        retainedRecovery = recovery
        access.saveRecovery(recovery)
    }

    private func persistNavigation() {
        guard let activation = navigationActivation, let search else { return }
        let reference: SubjectNavigationReference?
        if let id = path.last, let subject = snapshots[id],
            let family = SubjectNavigationFamily(
                rawValue: subject.object == "kana_vocabulary" ? "vocabulary" : subject.object) {
            reference = SubjectNavigationReference(family: family, identifier: .id(id))
        } else {
            reference = nil
        }
        navigation.update(
            SubjectNavigationRestorationState(
                root: .search(query: search.submittedQuery), presentedSubject: reference
            ), activation: activation)
        let recovery = OfflineReferenceBrowserRecovery(
            query: search.query, submittedQuery: search.submittedQuery, selectedSubjectID: path.last,
            onlineQueryAtSave: retainedRecovery?.onlineQueryAtSave
        )
        retainedRecovery = recovery
        access.saveRecovery(recovery)
    }
}
