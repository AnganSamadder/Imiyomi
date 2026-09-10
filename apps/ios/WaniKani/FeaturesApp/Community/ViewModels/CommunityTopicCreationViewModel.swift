import Combine
import Foundation
import WaniKaniCore

@MainActor
final class CommunityTopicCreationViewModel: ObservableObject {
    enum State: Equatable, Sendable {
        case idle
        case pending(CommunityTopicCreationAttempt)
        case succeeded(CommunityTopicCreationAttempt, CommunityTopic)
        case signedOut
        case permissionDenied
        case offline(CommunityTopicCreationAttempt)
        case serverError(CommunityTopicCreationAttempt, statusCode: Int)
        case rateLimited(CommunityTopicCreationAttempt, retryAt: Date)
        case retryable(CommunityTopicCreationAttempt, message: String)
        case ambiguous(CommunityTopicCreationAttempt)
        case reconciliationOffline(CommunityTopicCreationAttempt)
        case reconciliationServerError(CommunityTopicCreationAttempt, statusCode: Int)
        case reconciliationRateLimited(CommunityTopicCreationAttempt, retryAt: Date)
        case reconciliationRetryable(CommunityTopicCreationAttempt, message: String)
        case corruptLedger
        case failed(String)

        var createdTopic: CommunityTopic? {
            guard case .succeeded(_, let topic) = self else { return nil }
            return topic
        }

        var isPending: Bool {
            guard case .pending = self else { return false }
            return true
        }
    }

    @Published private(set) var isPresented = false
    @Published private(set) var draft = CommunityTopicDraft.empty
    @Published private(set) var state: State = .idle
    @Published private(set) var categories: [CommunityCategory] = []
    @Published private(set) var isReconciling = false

    private let clock: CommunityClockProtocol
    private let access: CommunityTopicCreationAccess
    private let reconciler: CommunityTopicCreationReconcilerProtocol?
    private let draftStore: CommunityTopicDraftStoreProtocol?
    private let transactionStore: CommunityTopicCreationTransactionStoreProtocol?
    private let mutationIDProvider: @MainActor () -> String
    private let afterAcceptedDraftClear: @MainActor () async -> Void
    private var draftPersistenceTask: Task<Void, Never>?

    init(
        clock: CommunityClockProtocol? = nil,
        access: CommunityTopicCreationAccess = .disabled,
        draftStore: CommunityTopicDraftStoreProtocol? = nil,
        transactionStore: CommunityTopicCreationTransactionStoreProtocol? = nil,
        reconciler: CommunityTopicCreationReconcilerProtocol? = nil,
        mutationIDProvider: @escaping @MainActor () -> String = { UUID().uuidString },
        afterAcceptedDraftClear: @escaping @MainActor () async -> Void = {}
    ) {
        self.clock = clock ?? SystemCommunityClock()
        self.access = access
        self.draftStore = draftStore
        self.transactionStore = transactionStore
        self.reconciler = reconciler ?? access.reconciler
        self.mutationIDProvider = mutationIDProvider
        self.afterAcceptedDraftClear = afterAcceptedDraftClear
    }

    var capability: CommunityActionCapability {
        switch access {
        case .fixture: .available
        case .signedOut: .signedOut
        case .permissionDenied: .permissionDenied
        case .disabled: .unavailable
        }
    }

    var validationMessage: String? {
        if draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Enter a topic title."
        }
        if draft.rawBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Enter a topic body."
        }
        return nil
    }

    var isDraftLocked: Bool { frozenAttempt != nil }

    var dismissActionTitle: String {
        guard case .succeeded = state else { return "Cancel" }
        return "Done"
    }

    var canDiscardDraft: Bool {
        guard draft.hasUserContent else { return false }
        return switch state {
        case .pending, .ambiguous, .serverError, .reconciliationOffline,
             .reconciliationServerError, .reconciliationRateLimited,
             .reconciliationRetryable, .corruptLedger, .succeeded:
            false
        case .idle, .signedOut, .permissionDenied, .offline,
             .rateLimited, .retryable, .failed:
            true
        }
    }

    func canSubmit(at date: Date? = nil) -> Bool {
        guard validationMessage == nil else { return false }
        switch state {
        case .idle, .offline, .retryable, .failed:
            return capability == .available
        case .rateLimited(_, let retryAt):
            return capability == .available
                && retryReferenceDate(for: date ?? clock.now) >= retryAt
        case .pending, .succeeded, .signedOut, .permissionDenied, .serverError,
             .ambiguous, .reconciliationOffline, .reconciliationServerError,
             .reconciliationRateLimited, .reconciliationRetryable, .corruptLedger:
            return false
        }
    }

    func canReconcile(at date: Date? = nil) -> Bool {
        guard reconciler != nil, !isReconciling else { return false }
        switch state {
        case .ambiguous, .serverError, .reconciliationOffline,
             .reconciliationServerError, .reconciliationRetryable:
            return true
        case .reconciliationRateLimited(_, let retryAt):
            return retryReferenceDate(for: date ?? clock.now) >= retryAt
        case .idle, .pending, .succeeded, .signedOut, .permissionDenied,
             .offline, .rateLimited, .retryable, .corruptLedger, .failed:
            return false
        }
    }

    func retrySecondsRemaining(at date: Date) -> Int {
        guard case .rateLimited(_, let retryAt) = state else { return 0 }
        return max(Int(ceil(retryAt.timeIntervalSince(retryReferenceDate(for: date)))), 0)
    }

    func present(
        selectedCategoryID: Int?,
        availableCategories: [CommunityCategory]
    ) async {
        categories = availableCategories
        switch capability {
        case .signedOut:
            state = .signedOut
            isPresented = false
            return
        case .permissionDenied:
            state = .permissionDenied
            isPresented = false
            return
        case .unavailable:
            state = .failed("Topic creation is unavailable for this session.")
            isPresented = false
            return
        case .available:
            break
        }

        await draftPersistenceTask?.value
        do {
            if let transaction = try await transactionStore?.loadTransaction() {
                draft = CommunityTopicDraft(
                    title: transaction.attempt.title,
                    rawBody: transaction.attempt.rawBody,
                    categoryID: transaction.attempt.categoryID
                )
                switch transaction.phase {
                case .pending:
                    let interrupted = CommunityTopicCreationTransaction(
                        attempt: transaction.attempt,
                        phase: .ambiguous
                    )
                    try await transactionStore?.saveTransaction(interrupted)
                    state = .ambiguous(transaction.attempt)
                case .offline:
                    state = .offline(transaction.attempt)
                case .serverError(let statusCode):
                    state = .serverError(transaction.attempt, statusCode: statusCode)
                case .rateLimited(let retryAt):
                    state = .rateLimited(transaction.attempt, retryAt: retryAt)
                case .retryable(let message):
                    state = .retryable(transaction.attempt, message: message)
                case .ambiguous:
                    state = .ambiguous(transaction.attempt)
                case .reconciliationOffline:
                    state = .reconciliationOffline(transaction.attempt)
                case .reconciliationServerError(let statusCode):
                    state = .reconciliationServerError(
                        transaction.attempt,
                        statusCode: statusCode
                    )
                case .reconciliationRateLimited(let retryAt):
                    state = .reconciliationRateLimited(
                        transaction.attempt,
                        retryAt: retryAt
                    )
                case .reconciliationRetryable(let message):
                    state = .reconciliationRetryable(
                        transaction.attempt,
                        message: message
                    )
                }
            } else if let saved = try await draftStore?.loadDraft() {
                draft = saved
                if case .succeeded = state { state = .idle }
            } else {
                draft = CommunityTopicDraft(
                    title: "",
                    rawBody: "",
                    categoryID: selectedCategoryID
                )
                if case .succeeded = state { state = .idle }
            }
            isPresented = true
        } catch {
            state = .corruptLedger
            isPresented = true
        }
    }

    func updateTitle(_ title: String) {
        guard !isDraftLocked, state != .corruptLedger else { return }
        draft.title = title
        persistDraftSoon()
    }

    func updateBody(_ body: String) {
        guard !isDraftLocked, state != .corruptLedger else { return }
        draft.rawBody = body
        persistDraftSoon()
    }

    func updateCategory(_ categoryID: Int?) {
        guard !isDraftLocked, state != .corruptLedger else { return }
        draft.categoryID = categoryID
        persistDraftSoon()
    }

    func dismiss() async {
        guard !state.isPending else { return }
        isPresented = false
        await persistDraft()
    }

    func discardDraft() async {
        guard canDiscardDraft else { return }
        await draftPersistenceTask?.value
        do {
            if let attempt = frozenAttempt {
                try await transactionStore?.clearTransaction(id: attempt.id)
            }
            try await draftStore?.clearDraft()
            draft = .empty
            state = .idle
            isPresented = false
        } catch {
            state = .corruptLedger
        }
    }

    func persistDraft() async {
        await draftPersistenceTask?.value
        guard state != .corruptLedger else { return }
        do {
            if draft.hasUserContent {
                try await draftStore?.saveDraft(draft)
            } else {
                try await draftStore?.clearDraft()
            }
        } catch {
            state = .corruptLedger
        }
    }

    func submit() async {
        switch capability {
        case .available:
            break
        case .signedOut:
            state = .signedOut
            return
        case .permissionDenied:
            state = .permissionDenied
            return
        case .unavailable:
            state = .failed("Topic creation is unavailable for this session.")
            return
        }
        guard canSubmit() else { return }
        guard let writer = access.writer,
              draftStore != nil,
              transactionStore != nil else {
            state = .failed("The isolated topic draft ledger is unavailable.")
            return
        }
        await draftPersistenceTask?.value

        let attempt = retryableAttempt ?? CommunityTopicCreationAttempt(
            id: mutationIDProvider(),
            title: draft.title,
            rawBody: draft.rawBody,
            categoryID: draft.categoryID,
            createdAt: clock.now
        )
        guard !attempt.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            state = .corruptLedger
            return
        }
        guard draft == CommunityTopicDraft(
            title: attempt.title,
            rawBody: attempt.rawBody,
            categoryID: attempt.categoryID
        ) else {
            state = .corruptLedger
            return
        }

        do {
            try await transactionStore?.saveTransaction(
                CommunityTopicCreationTransaction(attempt: attempt, phase: .pending)
            )
        } catch {
            state = .corruptLedger
            return
        }
        state = .pending(attempt)
        do {
            let topic = try await writer.createTopic(attempt)
            guard topic.id > 0, topic.title == attempt.title else {
                throw DiscourseError.invalidResponse
            }
            try await finishAccepted(attempt: attempt, topic: topic)
        } catch {
            guard state == .pending(attempt) else { return }
            await applyFailure(error, attempt: attempt)
        }
    }

    func reconcile() async {
        guard canReconcile() else { return }
        let attempt: CommunityTopicCreationAttempt
        switch state {
        case .ambiguous(let frozen), .serverError(let frozen, _),
             .reconciliationOffline(let frozen),
             .reconciliationServerError(let frozen, _),
             .reconciliationRateLimited(let frozen, _),
             .reconciliationRetryable(let frozen, _):
            attempt = frozen
        default:
            return
        }
        guard let reconciler else { return }
        isReconciling = true
        defer { isReconciling = false }
        do {
            switch try await reconciler.reconcileTopicCreation(attempt) {
            case .accepted(let topic):
                guard topic.id > 0, topic.title == attempt.title else {
                    let message = "Reconciliation returned a result that did not match the frozen topic. Try reconciliation again."
                    try await transactionStore?.saveTransaction(
                        CommunityTopicCreationTransaction(
                            attempt: attempt,
                            phase: .reconciliationRetryable(message: message)
                        )
                    )
                    state = .reconciliationRetryable(attempt, message: message)
                    return
                }
                try await finishAccepted(attempt: attempt, topic: topic)
            case .notAccepted:
                let message = "The prior create request was not accepted. It is safe to retry the exact frozen topic."
                try await transactionStore?.saveTransaction(
                    CommunityTopicCreationTransaction(
                        attempt: attempt,
                        phase: .retryable(message: message)
                    )
                )
                state = .retryable(attempt, message: message)
            case .unknown:
                let message = "Community could not determine whether the topic was accepted. Try reconciliation again."
                try await transactionStore?.saveTransaction(
                    CommunityTopicCreationTransaction(
                        attempt: attempt,
                        phase: .reconciliationRetryable(message: message)
                    )
                )
                state = .reconciliationRetryable(attempt, message: message)
            }
        } catch {
            await applyReconciliationFailure(error, attempt: attempt)
        }
    }

    private var frozenAttempt: CommunityTopicCreationAttempt? {
        switch state {
        case .pending(let attempt), .offline(let attempt), .serverError(let attempt, _),
             .rateLimited(let attempt, _), .retryable(let attempt, _), .ambiguous(let attempt),
             .reconciliationOffline(let attempt),
             .reconciliationServerError(let attempt, _),
             .reconciliationRateLimited(let attempt, _),
             .reconciliationRetryable(let attempt, _):
            attempt
        case .idle, .succeeded, .signedOut, .permissionDenied, .corruptLedger, .failed:
            nil
        }
    }

    private var retryableAttempt: CommunityTopicCreationAttempt? {
        switch state {
        case .offline(let attempt), .rateLimited(let attempt, _), .retryable(let attempt, _):
            attempt
        default:
            nil
        }
    }

    private func persistDraftSoon() {
        guard let draftStore else { return }
        let snapshot = draft
        let previous = draftPersistenceTask
        draftPersistenceTask = Task { @MainActor in
            await previous?.value
            do {
                if snapshot.hasUserContent {
                    try await draftStore.saveDraft(snapshot)
                } else {
                    try await draftStore.clearDraft()
                }
            } catch {
                state = .corruptLedger
            }
        }
    }

    private func finishAccepted(
        attempt: CommunityTopicCreationAttempt,
        topic: CommunityTopic
    ) async throws {
        try await draftStore?.clearDraft()
        draft = .empty
        await afterAcceptedDraftClear()
        try await transactionStore?.clearTransaction(id: attempt.id)
        state = .succeeded(attempt, topic)
    }

    private func applyReconciliationFailure(
        _ error: Error,
        attempt: CommunityTopicCreationAttempt
    ) async {
        let nextState: State
        let phase: CommunityTopicCreationTransaction.Phase
        switch error {
        case CommunityTopicCreationLocalError.corruptLedger,
             CommunityTopicCreationLocalError.mismatchedIdentity:
            state = .corruptLedger
            return
        case DiscourseError.requestNotSent, DiscourseError.transport:
            nextState = .reconciliationOffline(attempt)
            phase = .reconciliationOffline
        case DiscourseError.server(let statusCode):
            nextState = .reconciliationServerError(attempt, statusCode: statusCode)
            phase = .reconciliationServerError(statusCode: statusCode)
        case DiscourseError.rateLimited(let retryAfter):
            let retryAt = clock.now.addingTimeInterval(TimeInterval(max(retryAfter, 0)))
            nextState = .reconciliationRateLimited(attempt, retryAt: retryAt)
            phase = .reconciliationRateLimited(retryAt: retryAt)
        default:
            let message = "Reconciliation failed without changing the frozen topic. Try again."
            nextState = .reconciliationRetryable(attempt, message: message)
            phase = .reconciliationRetryable(message: message)
        }

        do {
            try await transactionStore?.saveTransaction(
                CommunityTopicCreationTransaction(attempt: attempt, phase: phase)
            )
            state = nextState
        } catch {
            state = .corruptLedger
        }
    }

    private func applyFailure(
        _ error: Error,
        attempt: CommunityTopicCreationAttempt
    ) async {
        let nextState: State
        let phase: CommunityTopicCreationTransaction.Phase?
        switch error {
        case CommunityTopicCreationLocalError.corruptLedger,
             CommunityTopicCreationLocalError.mismatchedIdentity:
            state = .corruptLedger
            return
        case DiscourseError.unauthorized:
            nextState = .signedOut
            phase = nil
        case DiscourseError.permissionDenied:
            nextState = .permissionDenied
            phase = nil
        case DiscourseError.requestNotSent:
            nextState = .offline(attempt)
            phase = .offline
        case DiscourseError.server(let statusCode):
            nextState = .serverError(attempt, statusCode: statusCode)
            phase = .serverError(statusCode: statusCode)
        case DiscourseError.rateLimited(let retryAfter):
            let retryAt = clock.now.addingTimeInterval(TimeInterval(max(retryAfter, 0)))
            nextState = .rateLimited(attempt, retryAt: retryAt)
            phase = .rateLimited(retryAt: retryAt)
        case DiscourseError.notAccepted(let statusCode):
            let message = "Community rejected this topic (status \(statusCode)). It is safe to retry the exact frozen topic."
            nextState = .retryable(attempt, message: message)
            phase = .retryable(message: message)
        case DiscourseError.responseLost, DiscourseError.transport,
             DiscourseError.decodeFailure, DiscourseError.invalidResponse:
            nextState = .ambiguous(attempt)
            phase = .ambiguous
        case DiscourseError.invalidURL, DiscourseError.invalidSearchQuery,
             DiscourseError.unsupportedSearchScope, DiscourseError.unsupportedWriteAction:
            nextState = .failed(error.localizedDescription)
            phase = nil
        default:
            nextState = .ambiguous(attempt)
            phase = .ambiguous
        }

        do {
            if let phase {
                try await transactionStore?.saveTransaction(
                    CommunityTopicCreationTransaction(attempt: attempt, phase: phase)
                )
            } else {
                try await transactionStore?.clearTransaction(id: attempt.id)
            }
            state = nextState
        } catch {
            state = .corruptLedger
        }
    }

    private func retryReferenceDate(for wallClockDate: Date) -> Date {
        clock.advancesWithWallClock ? wallClockDate : clock.now
    }
}
