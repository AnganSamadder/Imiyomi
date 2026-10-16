import Combine
import Foundation
import WaniKaniCore

protocol SubjectResurrectionRepositoryProtocol: Sendable {
    func resurrect(assignmentID: Int) async throws -> AssignmentSnapshot
}

struct RelatedSubjectItem: Identifiable, Equatable {
    let id: Int
    let subject: SubjectSnapshot?

    var isAvailable: Bool { subject != nil }
}

enum RelatedSubjectState: Equatable {
    case empty
    case loading
    case loaded([RelatedSubjectItem])
    case failed(String)

    var items: [RelatedSubjectItem] {
        guard case .loaded(let items) = self else { return [] }
        return items
    }

    var isPresented: Bool {
        switch self {
        case .empty:
            return false
        case .loading, .loaded, .failed:
            return true
        }
    }

    var errorMessage: String? {
        guard case .failed(let message) = self else { return nil }
        return message
    }
}

enum RelatedSubjectFamily: CaseIterable, Hashable {
    case components
    case visuallySimilar
    case amalgamations
}

private enum RelatedSubjectLoadOutcome: Equatable, Sendable {
    case completed
    case cancelled
    case suppressed
    case stale
}

private struct RelatedSubjectRequestOwnership {
    let family: RelatedSubjectFamily
    let generation: UInt
    let subjectID: Int
    let previousState: RelatedSubjectState
}

@MainActor
final class SubjectDetailViewModel: ObservableObject, Identifiable {
    enum State: Equatable {
        case idle
        case loading
        case loaded
        case unavailable
        case failed(String)
    }

    enum ResurrectionState: Equatable {
        case idle
        case submitting
        case succeeded
        case failed(String)
    }

    enum StudyMaterialMutationState: Equatable {
        case idle
        case pending(SubjectStudyMaterialMutationAttempt)
        case succeeded(SubjectStudyMaterialMutationAttempt)
        case offline(SubjectStudyMaterialMutationAttempt)
        case rateLimited(SubjectStudyMaterialMutationAttempt, retryAt: Date)
        case retryable(SubjectStudyMaterialMutationAttempt, message: String)
        case ambiguous(SubjectStudyMaterialMutationAttempt)
        case acceptedPendingCleanup(
            SubjectStudyMaterialMutationAttempt,
            SubjectStudyMaterialMutationResult
        )
        case corruptLedger
        case failed(String)

        var attempt: SubjectStudyMaterialMutationAttempt? {
            switch self {
            case .pending(let attempt), .succeeded(let attempt), .offline(let attempt),
                 .rateLimited(let attempt, _), .retryable(let attempt, _),
                 .ambiguous(let attempt), .acceptedPendingCleanup(let attempt, _):
                attempt
            case .idle, .corruptLedger, .failed:
                nil
            }
        }
    }

    @Published private(set) var state: State = .idle
    @Published private(set) var subject: SubjectSnapshot?
    @Published private(set) var lastSyncDate: Date?
    @Published private(set) var previousSubject: SubjectSnapshot?
    @Published private(set) var nextSubject: SubjectSnapshot?
    @Published private(set) var adjacentContentError: String?
    @Published private(set) var isAdjacentContentLoading = false
    @Published private(set) var isAdjacentContentInterrupted = false
    @Published private(set) var componentRelatedState: RelatedSubjectState = .empty
    @Published private(set) var amalgamationRelatedState: RelatedSubjectState = .empty
    @Published private(set) var visuallySimilarRelatedState: RelatedSubjectState = .empty
    @Published private(set) var relatedContentError: String?
    @Published private(set) var studyMaterial: StudyMaterialSnapshot?
    @Published private(set) var studyMaterialError: String?
    @Published private(set) var isStudyMaterialLoading = false
    @Published private(set) var isStudyMaterialSaving = false
    @Published private(set) var isStudyMaterialReconciling = false
    @Published private(set) var studyMaterialMutationState: StudyMaterialMutationState = .idle
    @Published private(set) var usagePatterns: [UsagePattern] = []
    @Published private(set) var selectedUsagePatternName: String?
    @Published private(set) var usagePatternsError: String?
    @Published private(set) var isUsagePatternsLoading = false
    @Published private(set) var assignment: AssignmentSnapshot?
    @Published private(set) var progressError: String?
    @Published private(set) var isProgressLoading = false
    @Published private(set) var reviewStatistic: ReviewStatisticData?
    @Published private(set) var statisticsError: String?
    @Published private(set) var isStatisticsLoading = false
    @Published private(set) var resurrectionState: ResurrectionState = .idle

    private let subjectID: Int
    private let repository: SubjectDetailRepositoryProtocol
    private let catalogRepository: SubjectCatalogRepositoryProtocol?
    private let relationsRepository: SubjectRelationsRepositoryProtocol
    private let studyMaterialRepository: StudyMaterialRepositoryProtocol
    private let usagePatternRepository: UsagePatternRepositoryProtocol
    private let progressRepository: SubjectProgressRepositoryProtocol
    private let statisticsRepository: SubjectStatisticsRepositoryProtocol
    private let resurrectionRepository: SubjectResurrectionRepositoryProtocol?
    private let clock: DashboardClock
    private let studyMaterialMutationWriter: (any SubjectStudyMaterialMutationWriterProtocol)?
    private let studyMaterialMutationStore: (any SubjectStudyMaterialMutationStoreProtocol)?
    private let studyMaterialMutationReconciler: (any SubjectStudyMaterialMutationReconcilerProtocol)?
    private let studyMaterialMutationIDProvider: @MainActor () -> String
    private var adjacentRequestGeneration: UInt = 0
    private var relatedRequestGenerations: [RelatedSubjectFamily: UInt] = [:]
    private var relatedRequestsInFlight: Set<RelatedSubjectFamily> = []

    init(
        subjectID: Int,
        repository: SubjectDetailRepositoryProtocol,
        catalogRepository: SubjectCatalogRepositoryProtocol? = nil,
        relationsRepository: SubjectRelationsRepositoryProtocol,
        studyMaterialRepository: StudyMaterialRepositoryProtocol,
        usagePatternRepository: UsagePatternRepositoryProtocol,
        progressRepository: SubjectProgressRepositoryProtocol,
        statisticsRepository: SubjectStatisticsRepositoryProtocol = EmptySubjectStatisticsRepository(),
        resurrectionRepository: SubjectResurrectionRepositoryProtocol? = nil,
        clock: DashboardClock = SystemDashboardClock(),
        studyMaterialMutationWriter: (any SubjectStudyMaterialMutationWriterProtocol)? = nil,
        studyMaterialMutationStore: (any SubjectStudyMaterialMutationStoreProtocol)? = nil,
        studyMaterialMutationReconciler: (any SubjectStudyMaterialMutationReconcilerProtocol)? = nil,
        studyMaterialMutationIDProvider: @escaping @MainActor () -> String = {
            UUID().uuidString
        }
    ) {
        self.subjectID = subjectID
        self.repository = repository
        self.catalogRepository = catalogRepository
        self.relationsRepository = relationsRepository
        self.studyMaterialRepository = studyMaterialRepository
        self.usagePatternRepository = usagePatternRepository
        self.progressRepository = progressRepository
        self.statisticsRepository = statisticsRepository
        self.resurrectionRepository = resurrectionRepository
        self.clock = clock
        self.studyMaterialMutationWriter = studyMaterialMutationWriter
        self.studyMaterialMutationStore = studyMaterialMutationStore
        self.studyMaterialMutationReconciler = studyMaterialMutationReconciler
        self.studyMaterialMutationIDProvider = studyMaterialMutationIDProvider
    }

    var supportsNativeResurrection: Bool {
        resurrectionRepository != nil &&
            (assignment?.burnedAt != nil || assignment?.srsStage == 9)
    }

    var canResurrect: Bool {
        supportsNativeResurrection && resurrectionState != .submitting
    }

    var isShowingStaleData: Bool {
        guard subject != nil, let lastSyncDate else { return false }
        return clock.currentDate().timeIntervalSince(lastSyncDate) >= 86_400
    }

    var selectedUsagePattern: UsagePattern? {
        guard let selectedUsagePatternName else { return usagePatterns.first }
        return usagePatterns.first { $0.name == selectedUsagePatternName }
    }

    var componentRelatedItems: [RelatedSubjectItem] { componentRelatedState.items }
    var amalgamationRelatedItems: [RelatedSubjectItem] { amalgamationRelatedState.items }
    var visuallySimilarRelatedItems: [RelatedSubjectItem] { visuallySimilarRelatedState.items }

    var componentSubjects: [SubjectSnapshot] {
        componentRelatedItems.compactMap(\.subject)
    }

    var amalgamationSubjects: [SubjectSnapshot] {
        amalgamationRelatedItems.compactMap(\.subject)
    }

    var visuallySimilarSubjects: [SubjectSnapshot] {
        visuallySimilarRelatedItems.compactMap(\.subject)
    }

    var isStudyMaterialDraftLocked: Bool {
        switch studyMaterialMutationState {
        case .pending, .offline, .rateLimited, .retryable, .ambiguous,
             .acceptedPendingCleanup:
            true
        case .idle, .succeeded, .corruptLedger, .failed:
            false
        }
    }

    var frozenStudyMaterialPayload: SubjectStudyMaterialMutationPayload? {
        guard isStudyMaterialDraftLocked else { return nil }
        return studyMaterialMutationState.attempt?.payload
    }

    var canRetryStudyMaterialMutation: Bool {
        canRetryStudyMaterialMutation(at: clock.currentDate())
    }

    func canRetryStudyMaterialMutation(at date: Date) -> Bool {
        switch studyMaterialMutationState {
        case .offline, .retryable, .acceptedPendingCleanup:
            true
        case .rateLimited(_, let retryAt):
            date >= retryAt
        case .idle, .pending, .succeeded, .ambiguous, .corruptLedger, .failed:
            false
        }
    }

    var canReconcileStudyMaterialMutation: Bool {
        guard studyMaterialMutationReconciler != nil, !isStudyMaterialReconciling else {
            return false
        }
        guard case .ambiguous = studyMaterialMutationState else { return false }
        return true
    }

    var canCancelStudyMaterialMutation: Bool {
        switch studyMaterialMutationState {
        case .offline, .rateLimited, .retryable:
            true
        case .idle, .pending, .succeeded, .ambiguous, .acceptedPendingCleanup,
             .corruptLedger, .failed:
            false
        }
    }

    func load() async {
        guard state == .idle else { return }
        state = .loading
        do {
            guard let subject = try await repository.fetchSubjectDetail(id: subjectID) else {
                resetContent()
                state = .unavailable
                return
            }

            self.subject = subject
            lastSyncDate = await catalogRepository?.fetchLastSuccessfulSyncDate()
            state = .loaded

            async let adjacent: Void = loadAdjacentSubjects(for: subject)
            async let relations: Void = loadRelations(for: subject)
            async let material: Void = loadStudyMaterial(for: subject)
            async let patterns: Void = loadUsagePatterns(for: subject)
            async let progress: Void = loadProgress(for: subject)
            async let statistics: Void = loadStatistics(for: subject)
            _ = await (adjacent, relations, material, patterns, progress, statistics)
            await restoreStudyMaterialMutation(for: subject)
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    /// The review sheet needs only the subject, confirmed notes, and any frozen
    /// save attempt. Do not load adjacent items, statistics, or enrichment here.
    func loadStudyMaterialEditor(isAllowed: @MainActor () -> Bool = { true }) async -> Bool {
        guard isAllowed(), !Task.isCancelled, state != .loading else { return false }
        state = .loading
        defer { if state == .loading { state = .idle } }
        do {
            guard !Task.isCancelled,
                  let loadedSubject = try await repository.fetchSubjectDetail(id: subjectID),
                  loadedSubject.id == subjectID else {
                state = .unavailable
                return false
            }
            guard isAllowed(), !Task.isCancelled else { return false }
            subject = loadedSubject
            await loadStudyMaterial(for: loadedSubject, isAllowed: isAllowed)
            guard isAllowed(), !Task.isCancelled else { return false }
            guard studyMaterialError == nil else {
                state = .failed("Your saved notes and synonyms could not be loaded.")
                return false
            }
            await restoreStudyMaterialMutation(for: loadedSubject)
            guard isAllowed(), !Task.isCancelled else { return false }
            guard studyMaterialMutationState != .corruptLedger else {
                state = .failed("Your saved changes could not be verified.")
                return false
            }
            state = .loaded
            return true
        } catch {
            state = .failed(error.localizedDescription)
            return false
        }
    }

    func retry() async {
        resetContent()
        state = .idle
        await load()
    }

    func retryRelatedContent(_ family: RelatedSubjectFamily) async {
        guard let subject else { return }
        let outcome = await loadRelatedSubjects(
            family,
            ids: relationIDs(for: family, subject: subject),
            subject: subject
        )
        guard outcome == .completed else { return }
        updateRelatedContentError()
    }

    func retryAdjacentContent() async {
        guard let subject else { return }
        await loadAdjacentSubjects(for: subject)
    }

    func retryStudyMaterial() async {
        guard let subject else { return }
        await loadStudyMaterial(for: subject)
    }

    func retryUsagePatterns() async {
        guard let subject else { return }
        await loadUsagePatterns(for: subject)
    }

    func retryProgress() async {
        guard let subject else { return }
        await loadProgress(for: subject)
    }

    func retryStatistics() async {
        guard let subject else { return }
        await loadStatistics(for: subject)
    }

    func resurrect() async {
        guard let assignment, let resurrectionRepository, canResurrect else { return }
        resurrectionState = .submitting
        do {
            self.assignment = try await resurrectionRepository.resurrect(
                assignmentID: assignment.id
            )
            resurrectionState = .succeeded
        } catch {
            resurrectionState = .failed(error.localizedDescription)
        }
    }

    func selectUsagePattern(named name: String) {
        guard usagePatterns.contains(where: { $0.name == name }) else { return }
        selectedUsagePatternName = name
    }

    func saveStudyMaterial(
        meaningNote: String?,
        readingNote: String?,
        meaningSynonyms: [String]
    ) async {
        guard subject != nil, !isStudyMaterialSaving else { return }

        guard studyMaterialMutationWriter != nil, studyMaterialMutationStore != nil else {
            await saveStudyMaterialDirectly(
                meaningNote: meaningNote,
                readingNote: readingNote,
                meaningSynonyms: meaningSynonyms
            )
            return
        }

        switch studyMaterialMutationState {
        case .idle, .succeeded, .failed:
            break
        case .pending, .offline, .rateLimited, .retryable, .ambiguous,
             .acceptedPendingCleanup, .corruptLedger:
            return
        }

        let attempt = SubjectStudyMaterialMutationAttempt(
            id: studyMaterialMutationIDProvider(),
            payload: SubjectStudyMaterialMutationPayload(
                subjectID: subjectID,
                meaningNote: normalizedOptionalText(meaningNote),
                readingNote: normalizedOptionalText(readingNote),
                meaningSynonyms: normalizedSynonyms(meaningSynonyms)
            ),
            createdAt: clock.currentDate()
        )
        guard !attempt.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            studyMaterialMutationState = .corruptLedger
            return
        }
        await submitStudyMaterialMutation(attempt)
    }

    func retryStudyMaterialMutation() async {
        switch studyMaterialMutationState {
        case .offline(let attempt), .retryable(let attempt, _):
            await submitStudyMaterialMutation(attempt)
        case .rateLimited(let attempt, let retryAt):
            guard clock.currentDate() >= retryAt else { return }
            await submitStudyMaterialMutation(attempt)
        case .acceptedPendingCleanup(let attempt, let result):
            await finishAcceptedStudyMaterialMutation(attempt: attempt, result: result)
        case .idle, .pending, .succeeded, .ambiguous, .corruptLedger, .failed:
            return
        }
    }

    func reconcileStudyMaterialMutation() async {
        guard case .ambiguous(let attempt) = studyMaterialMutationState,
              let reconciler = studyMaterialMutationReconciler,
              !isStudyMaterialReconciling else {
            return
        }

        isStudyMaterialReconciling = true
        defer { isStudyMaterialReconciling = false }
        let reconciliation: SubjectStudyMaterialMutationReconciliation
        do {
            reconciliation = try await reconciler.reconcileStudyMaterialMutation(attempt)
        } catch SubjectStudyMaterialMutationLocalError.invalidatedAccountGeneration {
            // The old account can no longer perform read-only reconciliation,
            // but the prior write may still have been accepted remotely.
            studyMaterialMutationState = .ambiguous(attempt)
            return
        } catch is SubjectStudyMaterialMutationLocalError {
            studyMaterialMutationState = .corruptLedger
            return
        } catch {
            studyMaterialMutationState = .ambiguous(attempt)
            return
        }

        switch reconciliation {
        case .accepted(let result):
            guard result.payload == attempt.payload else {
                studyMaterialMutationState = .ambiguous(attempt)
                return
            }
            await finishAcceptedStudyMaterialMutation(attempt: attempt, result: result)
        case .notAccepted:
            do {
                let message = "The previous save was not accepted. Retry the exact saved change."
                try await saveStudyMaterialTransaction(
                    attempt,
                    phase: .retryable(message: message)
                )
                studyMaterialMutationState = .retryable(attempt, message: message)
            } catch {
                studyMaterialMutationState = .corruptLedger
            }
        case .unknown:
            studyMaterialMutationState = .ambiguous(attempt)
        }
    }

    func cancelStudyMaterialMutation() async {
        guard canCancelStudyMaterialMutation,
              let attempt = studyMaterialMutationState.attempt,
              let studyMaterialMutationStore else {
            return
        }
        do {
            try await studyMaterialMutationStore.clearTransaction(id: attempt.id)
            studyMaterialMutationState = .idle
        } catch {
            studyMaterialMutationState = .corruptLedger
        }
    }

    private func saveStudyMaterialDirectly(
        meaningNote: String?,
        readingNote: String?,
        meaningSynonyms: [String]
    ) async {
        isStudyMaterialSaving = true
        studyMaterialError = nil
        defer { isStudyMaterialSaving = false }

        do {
            studyMaterial = try await studyMaterialRepository.upsertStudyMaterial(
                subjectID: subjectID,
                meaningNote: normalizedOptionalText(meaningNote),
                readingNote: normalizedOptionalText(readingNote),
                meaningSynonyms: normalizedSynonyms(meaningSynonyms)
            )
        } catch {
            studyMaterialError = error.localizedDescription
        }
    }

    private func submitStudyMaterialMutation(
        _ attempt: SubjectStudyMaterialMutationAttempt
    ) async {
        guard attempt.payload.subjectID == subjectID,
              let writer = studyMaterialMutationWriter,
              studyMaterialMutationStore != nil,
              !isStudyMaterialSaving else {
            return
        }

        isStudyMaterialSaving = true
        studyMaterialError = nil
        defer { isStudyMaterialSaving = false }

        do {
            try await saveStudyMaterialTransaction(attempt, phase: .pending)
        } catch {
            studyMaterialMutationState = .corruptLedger
            return
        }

        studyMaterialMutationState = .pending(attempt)
        do {
            let result = try await writer.submitStudyMaterialMutation(attempt)
            guard result.payload == attempt.payload else {
                throw SubjectStudyMaterialMutationError.invalidResponse
            }
            await finishAcceptedStudyMaterialMutation(attempt: attempt, result: result)
        } catch {
            await applyStudyMaterialMutationFailure(error, attempt: attempt)
        }
    }

    private func finishAcceptedStudyMaterialMutation(
        attempt: SubjectStudyMaterialMutationAttempt,
        result: SubjectStudyMaterialMutationResult
    ) async {
        guard result.payload == attempt.payload,
              let studyMaterialMutationStore else {
            studyMaterialMutationState = .corruptLedger
            return
        }

        do {
            try await studyMaterialMutationStore.saveTransaction(
                SubjectStudyMaterialMutationTransaction(
                    attempt: attempt,
                    phase: .accepted(result)
                )
            )
        } catch SubjectStudyMaterialMutationLocalError.invalidatedAccountGeneration {
            // The response may have been accepted, but it belongs to an
            // invalidated account partition. Do not publish it locally.
            studyMaterialMutationState = .ambiguous(attempt)
            return
        } catch {
            // The write already succeeded. Keep its exact result in memory and
            // never invoke the writer again while durable cleanup is retried.
            studyMaterial = result.snapshot
            studyMaterialMutationState = .acceptedPendingCleanup(attempt, result)
            return
        }

        do {
            try await studyMaterialMutationStore.clearTransaction(id: attempt.id)
            studyMaterial = result.snapshot
            studyMaterialMutationState = .succeeded(attempt)
        } catch SubjectStudyMaterialMutationLocalError.invalidatedAccountGeneration {
            studyMaterialMutationState = .ambiguous(attempt)
        } catch {
            studyMaterial = result.snapshot
            studyMaterialMutationState = .acceptedPendingCleanup(attempt, result)
        }
    }

    private func applyStudyMaterialMutationFailure(
        _ error: Error,
        attempt: SubjectStudyMaterialMutationAttempt
    ) async {
        let state: StudyMaterialMutationState
        let phase: SubjectStudyMaterialMutationTransaction.Phase

        switch error {
        case SubjectStudyMaterialMutationLocalError.corruptLedger,
             SubjectStudyMaterialMutationLocalError.mismatchedIdentity,
             SubjectStudyMaterialMutationLocalError.invalidatedAccountGeneration:
            studyMaterialMutationState = .corruptLedger
            return
        case SubjectStudyMaterialMutationError.requestNotSent:
            state = .offline(attempt)
            phase = .offline
        case SubjectStudyMaterialMutationError.rateLimited(let retryAfter):
            let retryAt = clock.currentDate().addingTimeInterval(
                TimeInterval(max(retryAfter, 0))
            )
            state = .rateLimited(attempt, retryAt: retryAt)
            phase = .rateLimited(retryAt: retryAt)
        case SubjectStudyMaterialMutationError.rejected(let statusCode):
            let message = "The save was rejected before acceptance (status \(statusCode)). Retry the exact saved change."
            state = .retryable(attempt, message: message)
            phase = .retryable(message: message)
        case SubjectStudyMaterialMutationError.unauthorized:
            let message = "WaniKani did not authorize this save. Check authentication before retrying the exact change."
            state = .retryable(attempt, message: message)
            phase = .retryable(message: message)
        case SubjectStudyMaterialMutationError.responseLost,
             SubjectStudyMaterialMutationError.server(statusCode: _),
             SubjectStudyMaterialMutationError.invalidResponse:
            state = .ambiguous(attempt)
            phase = .ambiguous
        default:
            state = .ambiguous(attempt)
            phase = .ambiguous
        }

        do {
            try await saveStudyMaterialTransaction(attempt, phase: phase)
            studyMaterialMutationState = state
        } catch SubjectStudyMaterialMutationLocalError.invalidatedAccountGeneration {
            if case .ambiguous = state {
                // Persistence for the old account was intentionally revoked.
                // Preserve the possibly-accepted disposition in memory and
                // keep retry/cancel disabled.
                studyMaterialMutationState = .ambiguous(attempt)
            } else {
                studyMaterialMutationState = .corruptLedger
            }
        } catch {
            studyMaterialMutationState = .corruptLedger
        }
    }

    private func saveStudyMaterialTransaction(
        _ attempt: SubjectStudyMaterialMutationAttempt,
        phase: SubjectStudyMaterialMutationTransaction.Phase
    ) async throws {
        guard let studyMaterialMutationStore else {
            throw SubjectStudyMaterialMutationLocalError.corruptLedger
        }
        try await studyMaterialMutationStore.saveTransaction(
            SubjectStudyMaterialMutationTransaction(attempt: attempt, phase: phase)
        )
    }

    private func restoreStudyMaterialMutation(for subject: SubjectSnapshot) async {
        guard let studyMaterialMutationStore else { return }
        do {
            guard let transaction = try await studyMaterialMutationStore.loadTransaction() else {
                return
            }
            let attempt = transaction.attempt
            guard attempt.payload.subjectID == subject.id,
                  !attempt.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw SubjectStudyMaterialMutationLocalError.mismatchedIdentity
            }

            switch transaction.phase {
            case .pending:
                try await studyMaterialMutationStore.saveTransaction(
                    SubjectStudyMaterialMutationTransaction(
                        attempt: attempt,
                        phase: .ambiguous
                    )
                )
                studyMaterialMutationState = .ambiguous(attempt)
            case .offline:
                studyMaterialMutationState = .offline(attempt)
            case .rateLimited(let retryAt):
                studyMaterialMutationState = .rateLimited(attempt, retryAt: retryAt)
            case .retryable(let message):
                studyMaterialMutationState = .retryable(attempt, message: message)
            case .ambiguous:
                studyMaterialMutationState = .ambiguous(attempt)
            case .accepted(let result):
                guard result.payload == attempt.payload else {
                    throw SubjectStudyMaterialMutationLocalError.mismatchedIdentity
                }
                studyMaterial = result.snapshot
                do {
                    try await studyMaterialMutationStore.clearTransaction(id: attempt.id)
                    studyMaterialMutationState = .succeeded(attempt)
                } catch {
                    studyMaterialMutationState = .acceptedPendingCleanup(attempt, result)
                }
            }
        } catch {
            studyMaterialMutationState = .corruptLedger
        }
    }

    private func resetContent() {
        invalidateRelatedRequests()
        adjacentRequestGeneration &+= 1
        isAdjacentContentLoading = false
        isAdjacentContentInterrupted = false
        subject = nil
        lastSyncDate = nil
        previousSubject = nil
        nextSubject = nil
        adjacentContentError = nil
        componentRelatedState = .empty
        amalgamationRelatedState = .empty
        visuallySimilarRelatedState = .empty
        relatedContentError = nil
        studyMaterial = nil
        studyMaterialError = nil
        isStudyMaterialSaving = false
        isStudyMaterialReconciling = false
        studyMaterialMutationState = .idle
        usagePatterns = []
        selectedUsagePatternName = nil
        usagePatternsError = nil
        assignment = nil
        progressError = nil
        reviewStatistic = nil
        statisticsError = nil
        resurrectionState = .idle
    }

    private func loadAdjacentSubjects(for subject: SubjectSnapshot) async {
        guard !isAdjacentContentLoading, let catalogRepository else { return }
        adjacentRequestGeneration &+= 1
        let generation = adjacentRequestGeneration
        isAdjacentContentLoading = true
        isAdjacentContentInterrupted = false
        previousSubject = nil
        nextSubject = nil
        adjacentContentError = nil
        defer {
            // A full retry can begin another read of the same subject before this one returns.
            if adjacentRequestGeneration == generation {
                isAdjacentContentLoading = false
            }
        }

        do {
            let orderedSubjects = try await catalogRepository.fetchSubjects(level: subject.level)
                .filter { $0.object == subject.object }
                .sorted(by: officialLessonOrder)
            try Task.checkCancellation()
            guard adjacentRequestGeneration == generation,
                  self.subject?.id == subject.id,
                  let index = orderedSubjects.firstIndex(where: { $0.id == subject.id }) else { return }
            if index > orderedSubjects.startIndex {
                previousSubject = orderedSubjects[orderedSubjects.index(before: index)]
            }
            let followingIndex = orderedSubjects.index(after: index)
            if followingIndex < orderedSubjects.endIndex {
                nextSubject = orderedSubjects[followingIndex]
            }
        } catch {
            guard adjacentRequestGeneration == generation,
                  self.subject?.id == subject.id else { return }
            if Task.isCancelled || error is CancellationError {
                isAdjacentContentInterrupted = true
                return
            }
            adjacentContentError = error.localizedDescription
        }
    }

    private func loadRelations(for subject: SubjectSnapshot) async {
        relatedContentError = nil
        let relationIDsByFamily = Dictionary(
            uniqueKeysWithValues: RelatedSubjectFamily.allCases.map { family in
                (family, relationIDs(for: family, subject: subject))
            }
        )

        let wasCancelled = await withTaskGroup(
            of: RelatedSubjectLoadOutcome.self,
            returning: Bool.self
        ) { group in
            for family in RelatedSubjectFamily.allCases {
                group.addTask { [weak self] in
                    guard let self else { return .stale }
                    return await self.loadRelatedSubjects(
                        family,
                        ids: relationIDsByFamily[family] ?? [],
                        subject: subject
                    )
                }
            }

            var cancelled = false
            for await outcome in group {
                if outcome == .cancelled {
                    cancelled = true
                    group.cancelAll()
                }
            }
            return cancelled
        }

        guard !wasCancelled, !Task.isCancelled, self.subject?.id == subject.id else { return }
        updateRelatedContentError()
    }

    private func loadRelatedSubjects(
        _ family: RelatedSubjectFamily,
        ids: [Int],
        subject: SubjectSnapshot
    ) async -> RelatedSubjectLoadOutcome {
        let requestIDs = orderedUnique(ids)
        guard self.subject?.id == subject.id else { return .stale }
        guard !Task.isCancelled else { return .cancelled }
        guard !requestIDs.isEmpty else {
            setRelatedState(.empty, for: family)
            return .completed
        }
        guard let ownership = beginRelatedRequest(
            family,
            subjectID: subject.id
        ) else {
            return .suppressed
        }
        defer { finishRelatedRequest(ownership) }

        do {
            let relations = try await relationsRepository.fetchSubjectDetails(ids: requestIDs)
            guard ownsRelatedRequest(ownership) else { return .stale }
            guard !Task.isCancelled else {
                restoreCancelledRelatedRequest(ownership)
                return .cancelled
            }
            let relationsByID = Dictionary(uniqueKeysWithValues: relations.map { ($0.id, $0) })
            setRelatedState(
                resolvedRelatedState(ids: requestIDs, relationsByID: relationsByID),
                for: family
            )
            return .completed
        } catch is CancellationError {
            guard ownsRelatedRequest(ownership) else { return .stale }
            restoreCancelledRelatedRequest(ownership)
            return .cancelled
        } catch {
            guard ownsRelatedRequest(ownership) else { return .stale }
            guard !Task.isCancelled else {
                restoreCancelledRelatedRequest(ownership)
                return .cancelled
            }
            setRelatedState(
                failedRelatedState(ids: requestIDs, message: error.localizedDescription),
                for: family
            )
            return .completed
        }
    }

    private func beginRelatedRequest(
        _ family: RelatedSubjectFamily,
        subjectID: Int
    ) -> RelatedSubjectRequestOwnership? {
        guard !relatedRequestsInFlight.contains(family) else { return nil }
        let previousState = relatedState(for: family)
        relatedRequestGenerations[family, default: 0] &+= 1
        let ownership = RelatedSubjectRequestOwnership(
            family: family,
            generation: relatedRequestGenerations[family] ?? 0,
            subjectID: subjectID,
            previousState: previousState
        )
        relatedRequestsInFlight.insert(family)
        setRelatedState(.loading, for: family)
        return ownership
    }

    private func ownsRelatedRequest(_ ownership: RelatedSubjectRequestOwnership) -> Bool {
        relatedRequestGenerations[ownership.family] == ownership.generation
            && relatedRequestsInFlight.contains(ownership.family)
            && subject?.id == ownership.subjectID
    }

    private func finishRelatedRequest(_ ownership: RelatedSubjectRequestOwnership) {
        guard relatedRequestGenerations[ownership.family] == ownership.generation else { return }
        relatedRequestsInFlight.remove(ownership.family)
    }

    private func restoreCancelledRelatedRequest(
        _ ownership: RelatedSubjectRequestOwnership
    ) {
        guard ownsRelatedRequest(ownership) else { return }
        setRelatedState(ownership.previousState, for: ownership.family)
    }

    private func invalidateRelatedRequests() {
        for family in RelatedSubjectFamily.allCases {
            relatedRequestGenerations[family, default: 0] &+= 1
        }
        relatedRequestsInFlight.removeAll()
    }

    private func relationIDs(
        for family: RelatedSubjectFamily,
        subject: SubjectSnapshot
    ) -> [Int] {
        switch family {
        case .components:
            subject.componentSubjectIDs
        case .visuallySimilar:
            subject.visuallySimilarSubjectIDs
        case .amalgamations:
            subject.amalgamationSubjectIDs
        }
    }

    private func setRelatedState(
        _ state: RelatedSubjectState,
        for family: RelatedSubjectFamily
    ) {
        switch family {
        case .components:
            componentRelatedState = state
        case .visuallySimilar:
            visuallySimilarRelatedState = state
        case .amalgamations:
            amalgamationRelatedState = state
        }
    }

    private func relatedState(for family: RelatedSubjectFamily) -> RelatedSubjectState {
        switch family {
        case .components:
            componentRelatedState
        case .visuallySimilar:
            visuallySimilarRelatedState
        case .amalgamations:
            amalgamationRelatedState
        }
    }

    private func updateRelatedContentError() {
        relatedContentError = [
            componentRelatedState,
            visuallySimilarRelatedState,
            amalgamationRelatedState
        ]
        .compactMap(\.errorMessage)
        .first
    }

    private func initialRelatedState(ids: [Int]) -> RelatedSubjectState {
        ids.isEmpty ? .empty : .loading
    }

    private func resolvedRelatedState(
        ids: [Int],
        relationsByID: [Int: SubjectSnapshot]
    ) -> RelatedSubjectState {
        guard !ids.isEmpty else { return .empty }
        return .loaded(ids.map { id in
            RelatedSubjectItem(id: id, subject: relationsByID[id])
        })
    }

    private func failedRelatedState(ids: [Int], message: String) -> RelatedSubjectState {
        ids.isEmpty ? .empty : .failed(message)
    }

    private func loadStudyMaterial(
        for subject: SubjectSnapshot,
        isAllowed: @MainActor () -> Bool = { true }
    ) async {
        guard isAllowed(), !Task.isCancelled else { return }
        isStudyMaterialLoading = true
        studyMaterialError = nil
        defer {
            if self.subject?.id == subject.id { isStudyMaterialLoading = false }
        }

        do {
            var material = try await studyMaterialRepository.fetchStudyMaterial(subjectID: subject.id)
            guard isAllowed(), !Task.isCancelled else { return }
            if material == nil {
                try await studyMaterialRepository.syncStudyMaterials(subjectIDs: [subject.id])
                guard isAllowed(), !Task.isCancelled else { return }
                material = try await studyMaterialRepository.fetchStudyMaterial(subjectID: subject.id)
            }
            guard isAllowed(), !Task.isCancelled, self.subject?.id == subject.id else { return }
            guard material == nil || material?.subjectID == subject.id else {
                studyMaterialError = "The saved notes belong to another item."
                return
            }
            studyMaterial = material
        } catch {
            guard isAllowed(), !Task.isCancelled, self.subject?.id == subject.id else { return }
            studyMaterialError = error.localizedDescription
        }
    }

    private func loadUsagePatterns(for subject: SubjectSnapshot) async {
        guard subject.object == "vocabulary" || subject.object == "kana_vocabulary" else {
            usagePatterns = []
            selectedUsagePatternName = nil
            usagePatternsError = nil
            return
        }

        isUsagePatternsLoading = true
        usagePatternsError = nil
        defer {
            if self.subject?.id == subject.id { isUsagePatternsLoading = false }
        }

        do {
            let patterns = try await usagePatternRepository.fetchUsagePatterns(for: subject)
            guard self.subject?.id == subject.id else { return }
            usagePatterns = patterns
            selectedUsagePatternName = patterns.first?.name
        } catch {
            guard self.subject?.id == subject.id else { return }
            usagePatternsError = error.localizedDescription
        }
    }

    private func loadProgress(for subject: SubjectSnapshot) async {
        isProgressLoading = true
        progressError = nil
        defer {
            if self.subject?.id == subject.id { isProgressLoading = false }
        }

        do {
            let assignment = try await progressRepository.fetchAssignment(subjectID: subject.id)
            guard self.subject?.id == subject.id else { return }
            self.assignment = assignment
        } catch {
            guard self.subject?.id == subject.id else { return }
            progressError = error.localizedDescription
        }
    }

    private func loadStatistics(for subject: SubjectSnapshot) async {
        isStatisticsLoading = true
        statisticsError = nil
        defer {
            if self.subject?.id == subject.id { isStatisticsLoading = false }
        }

        do {
            let statistic = try await statisticsRepository.fetchReviewStatistic(subjectID: subject.id)
            guard self.subject?.id == subject.id else { return }
            reviewStatistic = statistic
        } catch {
            guard self.subject?.id == subject.id else { return }
            statisticsError = error.localizedDescription
        }
    }

    private func orderedUnique(_ ids: [Int]) -> [Int] {
        var seen: Set<Int> = []
        return ids.filter { seen.insert($0).inserted }
    }

    private func officialLessonOrder(_ lhs: SubjectSnapshot, _ rhs: SubjectSnapshot) -> Bool {
        switch (lhs.lessonPosition, rhs.lessonPosition) {
        case let (lhsPosition?, rhsPosition?) where lhsPosition != rhsPosition:
            return lhsPosition < rhsPosition
        case (_?, nil):
            return true
        case (nil, _?):
            return false
        default:
            return lhs.id < rhs.id
        }
    }

    private func normalizedOptionalText(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private func normalizedSynonyms(_ values: [String]) -> [String] {
        var seen: Set<String> = []
        return values.compactMap { value in
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            let key = trimmed.lowercased()
            guard !trimmed.isEmpty, seen.insert(key).inserted else { return nil }
            return trimmed
        }
    }
}
