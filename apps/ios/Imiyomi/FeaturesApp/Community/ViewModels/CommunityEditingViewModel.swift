import Combine
import Foundation
import WaniKaniCore

@MainActor
final class CommunityEditingViewModel: ObservableObject {
    enum State: Equatable, Sendable {
        case idle
        case pending(CommunityEditingAttempt)
        case succeeded(CommunityEditingAttempt, CommunityEditingResult)
        case signedOut
        case permissionDenied
        case offline(CommunityEditingAttempt)
        case serverError(CommunityEditingAttempt, statusCode: Int)
        case rateLimited(CommunityEditingAttempt, retryAt: Date)
        case retryable(CommunityEditingAttempt, message: String)
        case ambiguous(CommunityEditingAttempt)
        case reconciliationOffline(CommunityEditingAttempt)
        case reconciliationServerError(CommunityEditingAttempt, statusCode: Int)
        case reconciliationRateLimited(CommunityEditingAttempt, retryAt: Date)
        case reconciliationRetryable(CommunityEditingAttempt, message: String)
        case targetConflict(frozen: CommunityEditingAttempt, requested: CommunityEditingTarget)
        case corruptLedger
        case failed(String)

        var editedResult: CommunityEditingResult? {
            guard case .succeeded(_, let result) = self else { return nil }
            return result
        }

        var isPending: Bool {
            guard case .pending = self else { return false }
            return true
        }
    }

    @Published private(set) var isPresented = false
    @Published private(set) var draft: CommunityEditingDraft?
    @Published private(set) var state: State = .idle
    @Published private(set) var categories: [CommunityCategory] = []
    @Published private(set) var isReconciling = false

    private let clock: CommunityClockProtocol
    private let access: CommunityEditingAccess
    private let reconciler: CommunityEditingReconcilerProtocol?
    private let draftStore: CommunityEditingDraftStoreProtocol?
    private let transactionStore: CommunityEditingTransactionStoreProtocol?
    private let mutationIDProvider: @MainActor () -> String
    private let afterAcceptedDraftClear: @MainActor () async -> Void
    private var draftPersistenceTask: Task<Void, Never>?

    init(
        clock: CommunityClockProtocol? = nil,
        access: CommunityEditingAccess = .disabled,
        draftStore: CommunityEditingDraftStoreProtocol? = nil,
        transactionStore: CommunityEditingTransactionStoreProtocol? = nil,
        reconciler: CommunityEditingReconcilerProtocol? = nil,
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
        guard let draft else { return "Choose Community content to edit." }
        switch draft.edited {
        case .postBody(let raw):
            if raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return "Enter a post body."
            }
        case .topicMetadata(let title, _):
            if title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return "Enter a topic title."
            }
        }
        if !draft.hasChanges { return "Make a change before saving." }
        return nil
    }

    var isDraftLocked: Bool { frozenAttempt != nil }

    var dismissActionTitle: String {
        guard case .succeeded = state else { return "Cancel" }
        return "Done"
    }

    var canDiscardDraft: Bool {
        guard draft?.hasChanges == true else { return false }
        return switch state {
        case .pending, .ambiguous, .serverError, .reconciliationOffline,
             .reconciliationServerError, .reconciliationRateLimited,
             .reconciliationRetryable, .targetConflict, .corruptLedger,
             .succeeded:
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
             .reconciliationRateLimited, .reconciliationRetryable, .targetConflict,
             .corruptLedger:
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
             .offline, .rateLimited, .retryable, .targetConflict, .corruptLedger,
             .failed:
            return false
        }
    }

    func retrySecondsRemaining(at date: Date) -> Int {
        let retryAt: Date
        switch state {
        case .rateLimited(_, let value), .reconciliationRateLimited(_, let value):
            retryAt = value
        default:
            return 0
        }
        return max(Int(ceil(retryAt.timeIntervalSince(retryReferenceDate(for: date)))), 0)
    }

    func present(
        subject: CommunityEditingSubject,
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
            state = .failed("Editing is unavailable for this session.")
            isPresented = false
            return
        case .available:
            guard subject.canEdit else {
                state = .permissionDenied
                isPresented = false
                return
            }
        }

        await draftPersistenceTask?.value
        do {
            if let transaction = try await transactionStore?.loadTransaction() {
                let restoredTransaction: CommunityEditingTransaction
                if transaction.phase == .pending {
                    restoredTransaction = CommunityEditingTransaction(
                        attempt: transaction.attempt,
                        phase: .ambiguous
                    )
                    try await transactionStore?.saveTransaction(restoredTransaction)
                } else {
                    restoredTransaction = transaction
                }
                draft = CommunityEditingDraft(
                    subject: restoredTransaction.attempt.subject,
                    edited: restoredTransaction.attempt.edited
                )
                guard restoredTransaction.attempt.target == subject.target else {
                    state = .targetConflict(
                        frozen: restoredTransaction.attempt,
                        requested: subject.target
                    )
                    isPresented = true
                    return
                }
                restore(restoredTransaction)
            } else if let saved = try await draftStore?.loadDraft(for: subject.target) {
                guard saved.subject == subject else {
                    state = .failed("The original Community content changed. Discard the saved draft before editing again.")
                    draft = saved
                    isPresented = true
                    return
                }
                draft = saved
                if case .succeeded = state { state = .idle }
            } else {
                draft = .unchanged(subject: subject)
                if case .succeeded = state { state = .idle }
            }
            isPresented = true
        } catch {
            state = .corruptLedger
            isPresented = true
        }
    }

    func updatePostBody(_ body: String) {
        guard !isDraftLocked, state != .corruptLedger, var draft,
              case .postBody = draft.edited else { return }
        draft.edited = .postBody(raw: body)
        self.draft = draft
        persistDraftSoon()
    }

    func updateTopicTitle(_ title: String) {
        guard !isDraftLocked, state != .corruptLedger, var draft,
              case .topicMetadata(_, let categoryID) = draft.edited else { return }
        draft.edited = .topicMetadata(title: title, categoryID: categoryID)
        self.draft = draft
        persistDraftSoon()
    }

    func updateTopicCategory(_ categoryID: Int?) {
        guard !isDraftLocked, state != .corruptLedger, var draft,
              case .topicMetadata(let title, _) = draft.edited else { return }
        draft.edited = .topicMetadata(title: title, categoryID: categoryID)
        self.draft = draft
        persistDraftSoon()
    }

    func dismiss() async {
        guard !state.isPending else { return }
        isPresented = false
        await persistDraft()
    }

    func discardDraft() async {
        guard canDiscardDraft, let target = draft?.subject.target else { return }
        await draftPersistenceTask?.value
        do {
            if let attempt = frozenAttempt {
                try await transactionStore?.clearTransaction(id: attempt.id)
            }
            try await draftStore?.clearDraft(for: target)
            draft = nil
            state = .idle
            isPresented = false
        } catch {
            state = .corruptLedger
        }
    }

    func persistDraft() async {
        await draftPersistenceTask?.value
        guard state != .corruptLedger, let draft else { return }
        do {
            if draft.hasChanges {
                try await draftStore?.saveDraft(draft)
            } else {
                try await draftStore?.clearDraft(for: draft.subject.target)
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
            state = .failed("Editing is unavailable for this session.")
            return
        }
        guard canSubmit(), let draft else { return }
        guard let writer = access.writer, draftStore != nil, transactionStore != nil else {
            state = .failed("The isolated editing ledger is unavailable.")
            return
        }
        await draftPersistenceTask?.value

        let attempt = retryableAttempt ?? CommunityEditingAttempt(
            id: mutationIDProvider(),
            subject: draft.subject,
            edited: draft.edited,
            createdAt: clock.now
        )
        guard !attempt.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              attempt.subject.canEdit,
              draft == CommunityEditingDraft(subject: attempt.subject, edited: attempt.edited) else {
            state = .corruptLedger
            return
        }

        do {
            try await transactionStore?.saveTransaction(
                CommunityEditingTransaction(attempt: attempt, phase: .pending)
            )
        } catch {
            state = .corruptLedger
            return
        }
        state = .pending(attempt)
        do {
            let result = try await writer.edit(attempt)
            guard resultMatches(result, attempt: attempt) else {
                throw DiscourseError.invalidResponse
            }
            try await finishAccepted(attempt: attempt, result: result)
        } catch {
            guard state == .pending(attempt) else { return }
            await applyFailure(error, attempt: attempt)
        }
    }

    func reconcile() async {
        guard canReconcile(), let attempt = reconcilableAttempt, let reconciler else { return }
        isReconciling = true
        defer { isReconciling = false }
        do {
            switch try await reconciler.reconcileEditing(attempt) {
            case .accepted(let result):
                guard resultMatches(result, attempt: attempt) else {
                    let message = "Reconciliation returned content that did not match the frozen edit. Try again."
                    try await save(
                        attempt,
                        phase: .reconciliationRetryable(message: message)
                    )
                    state = .reconciliationRetryable(attempt, message: message)
                    return
                }
                try await finishAccepted(attempt: attempt, result: result)
            case .notAccepted:
                let message = "The prior edit was not accepted. It is safe to retry the exact frozen change."
                try await save(attempt, phase: .retryable(message: message))
                state = .retryable(attempt, message: message)
            case .unknown:
                let message = "Community could not determine whether the edit was accepted. Try reconciliation again."
                try await save(
                    attempt,
                    phase: .reconciliationRetryable(message: message)
                )
                state = .reconciliationRetryable(attempt, message: message)
            }
        } catch {
            await applyReconciliationFailure(error, attempt: attempt)
        }
    }

    private var frozenAttempt: CommunityEditingAttempt? {
        switch state {
        case .pending(let attempt), .offline(let attempt), .serverError(let attempt, _),
             .rateLimited(let attempt, _), .retryable(let attempt, _), .ambiguous(let attempt),
             .reconciliationOffline(let attempt), .reconciliationServerError(let attempt, _),
             .reconciliationRateLimited(let attempt, _),
             .reconciliationRetryable(let attempt, _),
             .targetConflict(let attempt, _):
            attempt
        case .idle, .succeeded, .signedOut, .permissionDenied, .corruptLedger, .failed:
            nil
        }
    }

    private var retryableAttempt: CommunityEditingAttempt? {
        switch state {
        case .offline(let attempt), .rateLimited(let attempt, _), .retryable(let attempt, _):
            attempt
        default:
            nil
        }
    }

    private var reconcilableAttempt: CommunityEditingAttempt? {
        switch state {
        case .ambiguous(let attempt), .serverError(let attempt, _),
             .reconciliationOffline(let attempt), .reconciliationServerError(let attempt, _),
             .reconciliationRateLimited(let attempt, _),
             .reconciliationRetryable(let attempt, _):
            attempt
        default:
            nil
        }
    }

    private func persistDraftSoon() {
        guard let draftStore, let snapshot = draft else { return }
        let previous = draftPersistenceTask
        draftPersistenceTask = Task { @MainActor in
            await previous?.value
            do {
                if snapshot.hasChanges {
                    try await draftStore.saveDraft(snapshot)
                } else {
                    try await draftStore.clearDraft(for: snapshot.subject.target)
                }
            } catch {
                state = .corruptLedger
            }
        }
    }

    private func finishAccepted(
        attempt: CommunityEditingAttempt,
        result: CommunityEditingResult
    ) async throws {
        try await draftStore?.clearDraft(for: attempt.target)
        draft = nil
        await afterAcceptedDraftClear()
        try await transactionStore?.clearTransaction(id: attempt.id)
        state = .succeeded(attempt, result)
    }

    private func restore(_ transaction: CommunityEditingTransaction) {
        let attempt = transaction.attempt
        switch transaction.phase {
        case .pending, .ambiguous:
            state = .ambiguous(attempt)
        case .offline:
            state = .offline(attempt)
        case .serverError(let statusCode):
            state = .serverError(attempt, statusCode: statusCode)
        case .rateLimited(let retryAt):
            state = .rateLimited(attempt, retryAt: retryAt)
        case .retryable(let message):
            state = .retryable(attempt, message: message)
        case .reconciliationOffline:
            state = .reconciliationOffline(attempt)
        case .reconciliationServerError(let statusCode):
            state = .reconciliationServerError(attempt, statusCode: statusCode)
        case .reconciliationRateLimited(let retryAt):
            state = .reconciliationRateLimited(attempt, retryAt: retryAt)
        case .reconciliationRetryable(let message):
            state = .reconciliationRetryable(attempt, message: message)
        }
    }

    private func applyFailure(_ error: Error, attempt: CommunityEditingAttempt) async {
        let nextState: State
        let phase: CommunityEditingTransaction.Phase?
        switch error {
        case CommunityEditingLocalError.corruptLedger,
             CommunityEditingLocalError.mismatchedIdentity:
            state = .corruptLedger
            return
        case DiscourseError.unauthorized:
            nextState = .signedOut
            phase = nil
        case DiscourseError.permissionDenied:
            nextState = .permissionDenied
            phase = nil
        case DiscourseError.requestNotSent, DiscourseError.transport:
            nextState = .offline(attempt)
            phase = .offline
        case DiscourseError.rateLimited(let retryAfter):
            let retryAt = clock.now.addingTimeInterval(TimeInterval(max(retryAfter, 0)))
            nextState = .rateLimited(attempt, retryAt: retryAt)
            phase = .rateLimited(retryAt: retryAt)
        case DiscourseError.server(let statusCode):
            nextState = .serverError(attempt, statusCode: statusCode)
            phase = .serverError(statusCode: statusCode)
        case DiscourseError.responseLost:
            nextState = .ambiguous(attempt)
            phase = .ambiguous
        case DiscourseError.notAccepted(let statusCode):
            let message = "Community rejected this edit before acceptance (status \(statusCode)). Retry the exact frozen change."
            nextState = .retryable(attempt, message: message)
            phase = .retryable(message: message)
        default:
            nextState = .ambiguous(attempt)
            phase = .ambiguous
        }
        do {
            if let phase {
                try await save(attempt, phase: phase)
            } else {
                try await transactionStore?.clearTransaction(id: attempt.id)
            }
            state = nextState
        } catch {
            state = .corruptLedger
        }
    }

    private func applyReconciliationFailure(
        _ error: Error,
        attempt: CommunityEditingAttempt
    ) async {
        let nextState: State
        let phase: CommunityEditingTransaction.Phase
        switch error {
        case CommunityEditingLocalError.corruptLedger,
             CommunityEditingLocalError.mismatchedIdentity:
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
            let message = "Reconciliation failed without changing the frozen edit. Try again."
            nextState = .reconciliationRetryable(attempt, message: message)
            phase = .reconciliationRetryable(message: message)
        }
        do {
            try await save(attempt, phase: phase)
            state = nextState
        } catch {
            state = .corruptLedger
        }
    }

    private func save(
        _ attempt: CommunityEditingAttempt,
        phase: CommunityEditingTransaction.Phase
    ) async throws {
        try await transactionStore?.saveTransaction(
            CommunityEditingTransaction(attempt: attempt, phase: phase)
        )
    }

    private func resultMatches(
        _ result: CommunityEditingResult,
        attempt: CommunityEditingAttempt
    ) -> Bool {
        result.target == attempt.target && result.edited == attempt.edited
    }

    private func retryReferenceDate(for suppliedDate: Date) -> Date {
        max(suppliedDate, clock.now)
    }
}
