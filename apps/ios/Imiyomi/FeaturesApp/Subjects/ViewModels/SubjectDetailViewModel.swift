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

    // Opted into only by a presentation that explicitly retires this model.
    // Ordinary detail routes keep their existing lifetime.
    private var isRetired = false
    private let subjectID: Int
    private let repository: SubjectDetailRepositoryProtocol
    private let catalogRepository: SubjectCatalogRepositoryProtocol?
    private let relationsRepository: SubjectRelationsRepositoryProtocol
    private let studyMaterialRepository: StudyMaterialRepositoryProtocol
    private let usagePatternRepository: UsagePatternRepositoryProtocol?
    private let progressRepository: SubjectProgressRepositoryProtocol
    private let statisticsRepository: SubjectStatisticsRepositoryProtocol
    private let resurrectionRepository: SubjectResurrectionRepositoryProtocol?
    private let clock: DashboardClock
    private let studyMaterialMutationWriter: (any SubjectStudyMaterialMutationWriterProtocol)?
    private let studyMaterialMutationStore: (any SubjectStudyMaterialMutationStoreProtocol)?
    private let studyMaterialMutationReconciler: (any SubjectStudyMaterialMutationReconcilerProtocol)?
    private let studyMaterialMutationIDProvider: @MainActor () -> String
    private let studyMaterialSaveCoordinator: SubjectStudyMaterialSaveCoordinator
    private var studyMaterialRevision: UInt = 0
    // A transport may have completed after its account partition was revoked.
    // Keep that exact uncertainty even though its ledger is no longer readable.
    private var unpersistedStudyMaterialAttempt: SubjectStudyMaterialMutationAttempt?
    private var adjacentRequestGeneration: UInt = 0
    private var relatedRequestGenerations: [RelatedSubjectFamily: UInt] = [:]
    private var relatedRequestsInFlight: Set<RelatedSubjectFamily> = []

    init(
        subjectID: Int,
        repository: SubjectDetailRepositoryProtocol,
        catalogRepository: SubjectCatalogRepositoryProtocol? = nil,
        relationsRepository: SubjectRelationsRepositoryProtocol,
        studyMaterialRepository: StudyMaterialRepositoryProtocol,
        usagePatternRepository: UsagePatternRepositoryProtocol? = nil,
        progressRepository: SubjectProgressRepositoryProtocol,
        statisticsRepository: SubjectStatisticsRepositoryProtocol = EmptySubjectStatisticsRepository(),
        resurrectionRepository: SubjectResurrectionRepositoryProtocol? = nil,
        clock: DashboardClock = SystemDashboardClock(),
        studyMaterialMutationWriter: (any SubjectStudyMaterialMutationWriterProtocol)? = nil,
        studyMaterialMutationStore: (any SubjectStudyMaterialMutationStoreProtocol)? = nil,
        studyMaterialMutationReconciler: (any SubjectStudyMaterialMutationReconcilerProtocol)? = nil,
        studyMaterialSaveCoordinator: SubjectStudyMaterialSaveCoordinator = SubjectStudyMaterialSaveCoordinator(),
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
        self.studyMaterialSaveCoordinator = studyMaterialSaveCoordinator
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
        if isStudyMaterialSaving { return true }
        return switch studyMaterialMutationState {
        case .pending, .offline, .rateLimited, .retryable, .ambiguous,
             .acceptedPendingCleanup:
            true
        case .idle, .succeeded, .corruptLedger, .failed:
            false
        }
    }

    var canDismissStudyMaterialEditorAfterSave: Bool {
        guard !isRetired, !isStudyMaterialSaving, studyMaterialError == nil else { return false }
        switch studyMaterialMutationState {
        case .succeeded, .idle: return true
        default: return false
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

    /// Revoke publication synchronously, before a retiring sheet is torn down.
    /// This must not depend on cancellation being honored by a repository.
    func retire() {
        guard !isRetired else { return }
        isRetired = true
        studyMaterialRevision &+= 1
        resetContent()
        isStudyMaterialLoading = false
        isUsagePatternsLoading = false
        isProgressLoading = false
        isStatisticsLoading = false
        state = .unavailable
    }

    func load(includesAdjacentSubjects: Bool = true) async {
        guard !isRetired else { return }
        if state == .loaded {
            await refreshStudyMaterial()
            return
        }
        guard state == .idle else { return }
        state = .loading
        do {
            let loadedSubject = try await repository.fetchSubjectDetail(id: subjectID)
            guard !isRetired else { return }
            guard let subject = loadedSubject else {
                resetContent()
                state = .unavailable
                return
            }

            self.subject = subject
            let syncDate = await catalogRepository?.fetchLastSuccessfulSyncDate()
            guard !isRetired else { return }
            lastSyncDate = syncDate
            state = .loaded

            async let adjacent: Void = includesAdjacentSubjects ? loadAdjacentSubjects(for: subject) : ()
            async let relations: Void = loadRelations(for: subject)
            async let material: Void = refreshStudyMaterial()
            async let patterns: Void = loadUsagePatterns(for: subject)
            async let progress: Void = loadProgress(for: subject)
            async let statistics: Void = loadStatistics(for: subject)
            _ = await (adjacent, relations, material, patterns, progress, statistics)
        } catch {
            guard !isRetired else { return }
            state = Task.isCancelled || error is CancellationError ? .idle : .failed(error.localizedDescription)
        }
    }

    private func refreshStudyMaterial() async {
        guard !isRetired, let subject, !isStudyMaterialSaving else { return }
        await studyMaterialSaveCoordinator.acquire()
        if !isRetired, !Task.isCancelled {
            await loadStudyMaterial(for: subject)
            await restoreStudyMaterialMutation(for: subject)
        }
        await studyMaterialSaveCoordinator.release()
    }

    /// The review sheet needs only the subject, confirmed notes, and any frozen
    /// save attempt. Do not load adjacent items, statistics, or enrichment here.
    func loadStudyMaterialEditor(isAllowed: @MainActor () -> Bool = { true }) async -> Bool {
        guard !isRetired, isAllowed(), !Task.isCancelled, state != .loading else { return false }
        state = .loading
        defer { if state == .loading { state = .idle } }
        do {
            guard !isRetired, !Task.isCancelled else { return false }
            let loadedSubject = try await repository.fetchSubjectDetail(id: subjectID)
            guard !isRetired else { return false }
            guard let loadedSubject, loadedSubject.id == subjectID else {
                state = .unavailable
                return false
            }
            guard isAllowed(), !Task.isCancelled else { return false }
            subject = loadedSubject
            await studyMaterialSaveCoordinator.acquire()
            if !isRetired, isAllowed(), !Task.isCancelled {
                await loadStudyMaterial(for: loadedSubject, isAllowed: isAllowed)
                if !isRetired, isAllowed(), !Task.isCancelled {
                    await restoreStudyMaterialMutation(for: loadedSubject)
                }
            }
            await studyMaterialSaveCoordinator.release()
            guard !isRetired, isAllowed(), !Task.isCancelled else { return false }
            guard studyMaterialError == nil else {
                state = .failed("Your saved notes and synonyms could not be loaded.")
                return false
            }
            guard studyMaterialMutationState != .corruptLedger else {
                state = .failed("Your saved changes could not be verified.")
                return false
            }
            state = .loaded
            return true
        } catch {
            guard !isRetired else { return false }
            state = .failed(error.localizedDescription)
            return false
        }
    }

    func retry(includesAdjacentSubjects: Bool = true) async {
        guard !isRetired else { return }
        resetContent()
        state = .idle
        await load(includesAdjacentSubjects: includesAdjacentSubjects)
    }

    func retryRelatedContent(_ family: RelatedSubjectFamily) async {
        guard let subject else { return }
        let outcome = await loadRelatedSubjects(
            family,
            ids: relationIDs(for: family, subject: subject),
            subject: subject
        )
        guard !isRetired, outcome == .completed else { return }
        updateRelatedContentError()
    }

    func retryAdjacentContent() async {
        guard let subject else { return }
        await loadAdjacentSubjects(for: subject)
    }

    func retryStudyMaterial() async {
        await refreshStudyMaterial()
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
        guard !isRetired, let assignment, let resurrectionRepository, canResurrect else { return }
        resurrectionState = .submitting
        do {
            let restored = try await resurrectionRepository.resurrect(assignmentID: assignment.id)
            guard !isRetired else { return }
            self.assignment = restored
            resurrectionState = .succeeded
        } catch {
            guard !isRetired else { return }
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
        meaningSynonyms: [String],
        baseline: SubjectStudyMaterialEditBaseline? = nil,
        refreshBeforeSave: Bool = false,
        isAllowed: @MainActor () -> Bool = { true }
    ) async {
        let original = baseline ?? SubjectStudyMaterialEditBaseline(material: studyMaterial)
        let edited = SubjectStudyMaterialMutationPayload(
            subjectID: subjectID,
            meaningNote: normalizedOptionalText(meaningNote),
            readingNote: normalizedOptionalText(readingNote),
            meaningSynonyms: normalizedSynonyms(meaningSynonyms)
        )
        _ = await performStudyMaterialSave(isAllowed: isAllowed, refreshBeforeSave: refreshBeforeSave) { fresh in
            original.merging(edited, with: fresh)
        }
    }

    func saveStudySynonym(
        _ edit: StudySynonymEdit,
        isAllowed: @MainActor () -> Bool = { true }
    ) async -> Bool {
        await performStudyMaterialSave(isAllowed: isAllowed, refreshBeforeSave: true) { fresh in
            let current = fresh?.meaningSynonyms ?? []
            let edited = edit.applying(to: current)
            guard edited != current else { return nil }
            return SubjectStudyMaterialMutationPayload(
                subjectID: subjectID, meaningNote: fresh?.meaningNote,
                readingNote: fresh?.readingNote, meaningSynonyms: edited
            )
        }
    }

    private func performStudyMaterialSave(
        isAllowed: @MainActor () -> Bool,
        refreshBeforeSave: Bool,
        makePayload: (StudyMaterialSnapshot?) -> SubjectStudyMaterialMutationPayload?
    ) async -> Bool {
        guard !isRetired, isAllowed(), subject != nil, !isStudyMaterialDraftLocked else { return false }
        let verifyEmptyMaterial = studyMaterial == nil && studyMaterialError != nil
        // A previous success must not make a failed new edit dismiss its draft.
        switch studyMaterialMutationState {
        case .succeeded, .failed: studyMaterialMutationState = .idle
        default: break
        }
        // Lock the editor before the first suspension, including direct saves.
        isStudyMaterialSaving = true
        studyMaterialRevision &+= 1
        studyMaterialError = nil
        await studyMaterialSaveCoordinator.acquire()
        await saveStudyMaterialWhileOwned(
            isAllowed: isAllowed, refreshBeforeSave: refreshBeforeSave,
            verifyEmptyMaterial: verifyEmptyMaterial, makePayload: makePayload
        )
        await studyMaterialSaveCoordinator.release()
        if !isRetired { isStudyMaterialSaving = false }
        return isAllowed() && canDismissStudyMaterialEditorAfterSave
    }

    private func saveStudyMaterialWhileOwned(
        isAllowed: @MainActor () -> Bool,
        refreshBeforeSave: Bool,
        verifyEmptyMaterial: Bool,
        makePayload: (StudyMaterialSnapshot?) -> SubjectStudyMaterialMutationPayload?
    ) async {
        guard !isRetired else { return }
        guard isAllowed(), !Task.isCancelled else {
            studyMaterialError = "Saving was interrupted. Your draft has been kept."
            return
        }
        // Another recursive page may have left an uncertain attempt. Restore
        // its disposition before considering a new write under this ownership.
        if let subject {
            guard await restoreStudyMaterialMutation(for: subject) else { return }
        }
        switch studyMaterialMutationState {
        case .idle, .succeeded, .failed: break
        case .pending, .offline, .rateLimited, .retryable, .ambiguous,
             .acceptedPendingCleanup, .corruptLedger: return
        }

        var fresh: StudyMaterialSnapshot?
        do {
            guard !isRetired, isAllowed(), !Task.isCancelled else { throw CancellationError() }
            if refreshBeforeSave {
                try await studyMaterialRepository.syncStudyMaterials(subjectIDs: [subjectID])
                guard !isRetired, isAllowed(), !Task.isCancelled else { throw CancellationError() }
            }
            fresh = try await studyMaterialRepository.fetchStudyMaterial(subjectID: subjectID)
            if fresh == nil, verifyEmptyMaterial, !refreshBeforeSave, !isRetired, isAllowed(), !Task.isCancelled {
                try await studyMaterialRepository.syncStudyMaterials(subjectIDs: [subjectID])
                guard !isRetired, isAllowed(), !Task.isCancelled else {
                    throw CancellationError()
                }
                fresh = try await studyMaterialRepository.fetchStudyMaterial(subjectID: subjectID)
            }
            guard !isRetired else { return }
            guard fresh == nil || fresh?.subjectID == subjectID else {
                throw SubjectStudyMaterialMutationLocalError.mismatchedIdentity
            }
        } catch {
            guard !isRetired else { return }
            studyMaterialError = error.localizedDescription
            return
        }
        guard isAllowed(), !Task.isCancelled else {
            studyMaterialError = "Saving was interrupted. Your draft has been kept."
            return
        }
        studyMaterial = fresh
        guard let payload = makePayload(fresh) else { return }
        guard studyMaterialMutationWriter != nil, studyMaterialMutationStore != nil else {
            await saveStudyMaterialDirectly(payload)
            return
        }
        let attempt = SubjectStudyMaterialMutationAttempt(
            id: studyMaterialMutationIDProvider(), payload: payload, createdAt: clock.currentDate(),
            originalPayload: studyMaterialPayload(from: fresh)
        )
        guard !attempt.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            studyMaterialMutationState = .corruptLedger
            return
        }
        await submitStudyMaterialMutation(attempt, isAllowed: isAllowed)
    }

    func retryStudyMaterialMutation(isAllowed: @MainActor () -> Bool = { true }) async {
        guard !isRetired, isAllowed() else { return }
        guard !isStudyMaterialSaving else { return }
        let displayedAttempt = studyMaterialMutationState.attempt
        let hadAcceptedResult: Bool
        if case .acceptedPendingCleanup = studyMaterialMutationState {
            hadAcceptedResult = true
        } else {
            hadAcceptedResult = false
        }
        isStudyMaterialSaving = true
        studyMaterialRevision &+= 1
        await studyMaterialSaveCoordinator.acquire()
        await retryStudyMaterialMutationWhileOwned(
            displayedAttempt: displayedAttempt, hadAcceptedResult: hadAcceptedResult, isAllowed: isAllowed
        )
        await studyMaterialSaveCoordinator.release()
        if !isRetired { isStudyMaterialSaving = false }
    }

    private func retryStudyMaterialMutationWhileOwned(
        displayedAttempt: SubjectStudyMaterialMutationAttempt?, hadAcceptedResult: Bool,
        isAllowed: @MainActor () -> Bool
    ) async {
        guard !isRetired, isAllowed(), !Task.isCancelled,
              studyMaterialMutationState.attempt == displayedAttempt else { return }
        // A queued refresh may have adopted a different page's attempt while
        // Retry waited for ownership. Only retry the change the user saw.
        if let subject, studyMaterialMutationStore != nil {
            guard await restoreStudyMaterialMutation(for: subject) else { return }
            // Restoration already attempted cleanup using the accepted result.
            if hadAcceptedResult { return }
            guard studyMaterialMutationState.attempt == displayedAttempt else { return }
        }
        guard !isRetired, isAllowed(), !Task.isCancelled else { return }
        switch studyMaterialMutationState {
        case .offline(let attempt), .retryable(let attempt, _):
            await retryStudyMaterialMutation(attempt, isAllowed: isAllowed)
        case .rateLimited(let attempt, let retryAt):
            guard clock.currentDate() >= retryAt else { return }
            await retryStudyMaterialMutation(attempt, isAllowed: isAllowed)
        case .acceptedPendingCleanup(let attempt, let result):
            await finishAcceptedStudyMaterialMutation(attempt: attempt, result: result)
        case .idle, .pending, .succeeded, .ambiguous, .corruptLedger, .failed:
            return
        }
    }

    private func retryStudyMaterialMutation(
        _ attempt: SubjectStudyMaterialMutationAttempt,
        isAllowed: @MainActor () -> Bool
    ) async {
        do {
            try await studyMaterialRepository.syncStudyMaterials(subjectIDs: [subjectID])
            guard !isRetired, isAllowed(), !Task.isCancelled else { return }
            let material = try await studyMaterialRepository.fetchStudyMaterial(subjectID: subjectID)
            guard !isRetired, isAllowed(), !Task.isCancelled else { return }
            guard material == nil || material?.subjectID == subjectID else {
                throw SubjectStudyMaterialMutationLocalError.mismatchedIdentity
            }
            let current = studyMaterialPayload(from: material)
            if let material, current == attempt.payload {
                await finishAcceptedStudyMaterialMutation(
                    attempt: attempt, result: SubjectStudyMaterialMutationResult(snapshot: material)
                )
                return
            }
            // Older ledgers lack a baseline. They may still create a missing
            // record, but cannot safely replace an existing record.
            let hasConflict = if let original = attempt.originalPayload {
                current != original
            } else {
                material != nil
            }
            if hasConflict {
                studyMaterial = material
                studyMaterialError = "Review this saved change. Cancel it and reapply your edits to the latest values."
                return
            }
        } catch {
            guard !isRetired, isAllowed(), !Task.isCancelled else { return }
            studyMaterialError = error.localizedDescription
            return
        }
        await submitStudyMaterialMutation(attempt, isAllowed: isAllowed)
    }

    private func studyMaterialPayload(from material: StudyMaterialSnapshot?) -> SubjectStudyMaterialMutationPayload {
        SubjectStudyMaterialMutationPayload(
            subjectID: subjectID, meaningNote: material?.meaningNote,
            readingNote: material?.readingNote, meaningSynonyms: material?.meaningSynonyms ?? []
        )
    }

    func reconcileStudyMaterialMutation(isAllowed: @MainActor () -> Bool = { true }) async {
        guard !isRetired, isAllowed() else { return }
        guard canReconcileStudyMaterialMutation, !isStudyMaterialSaving else { return }
        let displayedAttempt = studyMaterialMutationState.attempt
        isStudyMaterialSaving = true
        studyMaterialRevision &+= 1
        await studyMaterialSaveCoordinator.acquire()
        let ledgerIsCurrent = if let subject { await restoreStudyMaterialMutation(for: subject) } else { false }
        if !isRetired, isAllowed(), !Task.isCancelled,
           ledgerIsCurrent, studyMaterialMutationState.attempt == displayedAttempt {
            await reconcileStudyMaterialMutationWhileOwned()
        }
        await studyMaterialSaveCoordinator.release()
        if !isRetired { isStudyMaterialSaving = false }
    }

    private func reconcileStudyMaterialMutationWhileOwned() async {
        guard !isRetired else { return }
        guard case .ambiguous(let attempt) = studyMaterialMutationState,
              let reconciler = studyMaterialMutationReconciler,
              !isStudyMaterialReconciling else {
            return
        }

        isStudyMaterialReconciling = true
        studyMaterialError = nil
        defer { if !isRetired { isStudyMaterialReconciling = false } }
        let reconciliation: SubjectStudyMaterialMutationReconciliation
        do {
            reconciliation = try await reconciler.reconcileStudyMaterialMutation(attempt)
        } catch let denial as WaniKaniAccessDenial {
            guard !isRetired else { return }
            // A failed read says nothing about the original write.
            studyMaterialError = denial.localizedDescription
            return
        } catch SubjectStudyMaterialMutationLocalError.invalidatedAccountGeneration {
            guard !isRetired else { return }
            // The old account can no longer perform read-only reconciliation,
            // but the prior write may still have been accepted remotely.
            unpersistedStudyMaterialAttempt = attempt
            studyMaterialMutationState = .ambiguous(attempt)
            return
        } catch is SubjectStudyMaterialMutationLocalError {
            guard !isRetired else { return }
            studyMaterialMutationState = .corruptLedger
            return
        } catch {
            guard !isRetired else { return }
            studyMaterialMutationState = .ambiguous(attempt)
            return
        }

        switch reconciliation {
        case .accepted(let result):
            guard result.payload == attempt.payload else {
                guard !isRetired else { return }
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
                guard !isRetired else { return }
                studyMaterialMutationState = .retryable(attempt, message: message)
            } catch {
                guard !isRetired else { return }
                studyMaterialMutationState = .corruptLedger
            }
        case .unknown:
            guard !isRetired else { return }
            studyMaterialMutationState = .ambiguous(attempt)
        }
    }

    func cancelStudyMaterialMutation() async {
        guard !isRetired else { return }
        guard canCancelStudyMaterialMutation, !isStudyMaterialSaving else { return }
        let displayedAttempt = studyMaterialMutationState.attempt
        isStudyMaterialSaving = true
        await studyMaterialSaveCoordinator.acquire()
        let ledgerIsCurrent = if let subject { await restoreStudyMaterialMutation(for: subject) } else { false }
        if !isRetired, ledgerIsCurrent, studyMaterialMutationState.attempt == displayedAttempt {
            await cancelStudyMaterialMutationWhileOwned()
        }
        await studyMaterialSaveCoordinator.release()
        if !isRetired { isStudyMaterialSaving = false }
    }

    private func cancelStudyMaterialMutationWhileOwned() async {
        guard !isRetired else { return }
        guard canCancelStudyMaterialMutation,
              let attempt = studyMaterialMutationState.attempt,
              let studyMaterialMutationStore else {
            return
        }
        do {
            try await studyMaterialMutationStore.clearTransaction(id: attempt.id)
            guard !isRetired else { return }
            studyMaterialMutationState = .idle
        } catch {
            guard !isRetired else { return }
            studyMaterialMutationState = .corruptLedger
        }
    }

    private func saveStudyMaterialDirectly(_ payload: SubjectStudyMaterialMutationPayload) async {
        guard !isRetired else { return }
        do {
            let material = try await studyMaterialRepository.upsertStudyMaterial(
                subjectID: subjectID,
                meaningNote: payload.meaningNote,
                readingNote: payload.readingNote,
                meaningSynonyms: payload.meaningSynonyms
            )
            guard !isRetired else { return }
            studyMaterial = material
        } catch {
            guard !isRetired else { return }
            studyMaterialError = error.localizedDescription
        }
    }

    private func submitStudyMaterialMutation(
        _ attempt: SubjectStudyMaterialMutationAttempt,
        isAllowed: @MainActor () -> Bool
    ) async {
        guard !isRetired, isAllowed(), !Task.isCancelled else { return }
        guard attempt.payload.subjectID == subjectID,
              let writer = studyMaterialMutationWriter,
              studyMaterialMutationStore != nil else {
            return
        }

        studyMaterialError = nil
        do {
            try await saveStudyMaterialTransaction(attempt, phase: .pending)
        } catch {
            guard !isRetired else { return }
            studyMaterialMutationState = .corruptLedger
            return
        }

        guard !isRetired, isAllowed(), !Task.isCancelled else {
            // The pending write completed, but transport has not started. Keep
            // the frozen edit safely retryable in this account's ledger.
            await applyStudyMaterialMutationFailure(
                SubjectStudyMaterialMutationError.requestNotSent, attempt: attempt
            )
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
            guard !isRetired else { return }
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
            guard !isRetired else { return }
        } catch SubjectStudyMaterialMutationLocalError.invalidatedAccountGeneration {
            guard !isRetired else { return }
            // The response may have been accepted, but it belongs to an
            // invalidated account partition. Do not publish it locally.
            unpersistedStudyMaterialAttempt = attempt
            studyMaterialMutationState = .ambiguous(attempt)
            return
        } catch {
            guard !isRetired else { return }
            // The write already succeeded. Keep its exact result in memory and
            // never invoke the writer again while durable cleanup is retried.
            studyMaterial = result.snapshot
            studyMaterialMutationState = .acceptedPendingCleanup(attempt, result)
            return
        }

        do {
            try await studyMaterialMutationStore.clearTransaction(id: attempt.id)
            guard !isRetired else { return }
            studyMaterial = result.snapshot
            studyMaterialMutationState = .succeeded(attempt)
        } catch SubjectStudyMaterialMutationLocalError.invalidatedAccountGeneration {
            guard !isRetired else { return }
            unpersistedStudyMaterialAttempt = attempt
            studyMaterialMutationState = .ambiguous(attempt)
        } catch {
            guard !isRetired else { return }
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
            guard !isRetired else { return }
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
        case let denial as WaniKaniAccessDenial:
            let message = denial.localizedDescription
            state = .retryable(attempt, message: message)
            phase = .retryable(message: message)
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
            guard !isRetired else { return }
            studyMaterialMutationState = state
        } catch SubjectStudyMaterialMutationLocalError.invalidatedAccountGeneration {
            guard !isRetired else { return }
            if case .ambiguous = state {
                // Persistence for the old account was intentionally revoked.
                // Preserve the possibly-accepted disposition in memory and
                // keep retry/cancel disabled.
                unpersistedStudyMaterialAttempt = attempt
                studyMaterialMutationState = .ambiguous(attempt)
            } else {
                studyMaterialMutationState = .corruptLedger
            }
        } catch {
            guard !isRetired else { return }
            studyMaterialMutationState = .corruptLedger
        }
    }

    private func saveStudyMaterialTransaction(
        _ attempt: SubjectStudyMaterialMutationAttempt,
        phase: SubjectStudyMaterialMutationTransaction.Phase
    ) async throws {
        // Callers own one already-started, subject-scoped attempt. Retirement
        // revokes publication and new transport, not its durable disposition.
        // The original store still enforces account-generation validity.
        guard let studyMaterialMutationStore else {
            throw SubjectStudyMaterialMutationLocalError.corruptLedger
        }
        try await studyMaterialMutationStore.saveTransaction(
            SubjectStudyMaterialMutationTransaction(attempt: attempt, phase: phase)
        )
    }

    @discardableResult
    private func restoreStudyMaterialMutation(for subject: SubjectSnapshot) async -> Bool {
        guard !isRetired else { return false }
        guard let studyMaterialMutationStore else { return true }
        do {
            let loadedTransaction = try await studyMaterialMutationStore.loadTransaction()
            guard !isRetired else { return false }
            guard let transaction = loadedTransaction else {
                if case .succeeded = studyMaterialMutationState { return true }
                studyMaterialMutationState = .idle
                return true
            }
            let attempt = transaction.attempt
            guard attempt.payload.subjectID == subject.id,
                  !attempt.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw SubjectStudyMaterialMutationLocalError.mismatchedIdentity
            }

            if case .acceptedPendingCleanup(let knownAttempt, let result) = studyMaterialMutationState,
               knownAttempt == attempt {
                await finishAcceptedStudyMaterialMutation(attempt: knownAttempt, result: result)
                return !isRetired && unpersistedStudyMaterialAttempt != knownAttempt
            }
            try await restoreStudyMaterialPhase(transaction, store: studyMaterialMutationStore)
            return !isRetired
        } catch SubjectStudyMaterialMutationLocalError.invalidatedAccountGeneration {
            guard !isRetired else { return false }
            if let attempt = unpersistedStudyMaterialAttempt, attempt.payload.subjectID == subject.id {
                studyMaterialMutationState = .ambiguous(attempt)
            } else {
                studyMaterialMutationState = .corruptLedger
            }
            return false
        } catch {
            guard !isRetired else { return false }
            studyMaterialMutationState = .corruptLedger
            return false
        }
    }

    private func restoreStudyMaterialPhase(
        _ transaction: SubjectStudyMaterialMutationTransaction,
        store: any SubjectStudyMaterialMutationStoreProtocol
    ) async throws {
        guard !isRetired else { return }
        let attempt = transaction.attempt
        switch transaction.phase {
        case .pending:
            try await store.saveTransaction(
                SubjectStudyMaterialMutationTransaction(
                    attempt: attempt,
                    phase: .ambiguous
                )
            )
            guard !isRetired else { return }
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
                try await store.clearTransaction(id: attempt.id)
                guard !isRetired else { return }
                studyMaterialMutationState = .succeeded(attempt)
            } catch {
                guard !isRetired else { return }
                studyMaterialMutationState = .acceptedPendingCleanup(attempt, result)
            }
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
        guard !isRetired, !isAdjacentContentLoading, let catalogRepository else { return }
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
        guard !isRetired else { return }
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

        guard !isRetired, !wasCancelled, !Task.isCancelled, self.subject?.id == subject.id else { return }
        updateRelatedContentError()
    }

    private func loadRelatedSubjects(
        _ family: RelatedSubjectFamily,
        ids: [Int],
        subject: SubjectSnapshot
    ) async -> RelatedSubjectLoadOutcome {
        let requestIDs = orderedUnique(ids)
        guard !isRetired, self.subject?.id == subject.id else { return .stale }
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
        !isRetired && relatedRequestGenerations[ownership.family] == ownership.generation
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
        guard !isRetired, isAllowed(), !Task.isCancelled else { return }
        let revision = studyMaterialRevision
        isStudyMaterialLoading = true
        studyMaterialError = nil
        defer {
            if self.subject?.id == subject.id { isStudyMaterialLoading = false }
        }

        do {
            var material = try await studyMaterialRepository.fetchStudyMaterial(subjectID: subject.id)
            guard !isRetired, isAllowed(), !Task.isCancelled else { return }
            if material == nil {
                try await studyMaterialRepository.syncStudyMaterials(subjectIDs: [subject.id])
                guard !isRetired, isAllowed(), !Task.isCancelled else { return }
                material = try await studyMaterialRepository.fetchStudyMaterial(subjectID: subject.id)
            }
            guard !isRetired, isAllowed(), !Task.isCancelled, self.subject?.id == subject.id else { return }
            guard material == nil || material?.subjectID == subject.id else {
                studyMaterialError = "The saved notes belong to another item."
                return
            }
            guard revision == studyMaterialRevision, !isStudyMaterialSaving else { return }
            studyMaterial = material
        } catch {
            guard !isRetired, isAllowed(), !Task.isCancelled, self.subject?.id == subject.id,
                  revision == studyMaterialRevision, !isStudyMaterialSaving else { return }
            studyMaterialError = error.localizedDescription
        }
    }

    private func loadUsagePatterns(for subject: SubjectSnapshot) async {
        guard !isRetired, let usagePatternRepository else { return }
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
            guard !isRetired, self.subject?.id == subject.id else { return }
            usagePatterns = patterns
            selectedUsagePatternName = patterns.first?.name
        } catch {
            guard !isRetired, self.subject?.id == subject.id else { return }
            usagePatternsError = error.localizedDescription
        }
    }

    private func loadProgress(for subject: SubjectSnapshot) async {
        guard !isRetired else { return }
        isProgressLoading = true
        progressError = nil
        defer {
            if self.subject?.id == subject.id { isProgressLoading = false }
        }

        do {
            let assignment = try await progressRepository.fetchAssignment(subjectID: subject.id)
            guard !isRetired, self.subject?.id == subject.id else { return }
            self.assignment = assignment
        } catch {
            guard !isRetired, self.subject?.id == subject.id else { return }
            progressError = error.localizedDescription
        }
    }

    private func loadStatistics(for subject: SubjectSnapshot) async {
        guard !isRetired else { return }
        isStatisticsLoading = true
        statisticsError = nil
        defer {
            if self.subject?.id == subject.id { isStatisticsLoading = false }
        }

        do {
            let statistic = try await statisticsRepository.fetchReviewStatistic(subjectID: subject.id)
            guard !isRetired, self.subject?.id == subject.id else { return }
            reviewStatistic = statistic
        } catch {
            guard !isRetired, self.subject?.id == subject.id else { return }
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
