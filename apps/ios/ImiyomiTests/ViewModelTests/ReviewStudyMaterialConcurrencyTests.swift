#if canImport(WaniKani)
import Foundation
import Testing
import WaniKaniCore
@testable import WaniKani

@MainActor
struct ReviewStudyMaterialConcurrencyTests {
    private let materials = MockStudyMaterialRepository()

    @Test func failedReadAfterPreviousSuccessDoesNotDismissNewDraftAsSucceeded() async throws {
        materials.materialsBySubjectID[151] = confirmedMaterial
        let sut = makeSUT()
        try #require(await sut.loadStudyMaterialEditor())
        await sut.saveStudyMaterial(meaningNote: "Saved", readingNote: nil, meaningSynonyms: [])
        guard case .succeeded = sut.studyMaterialMutationState else {
            Issue.record("First save must succeed")
            return
        }
        materials.error = ConcurrencyReadError.unavailable
        await sut.saveStudyMaterial(meaningNote: "Unsaved draft", readingNote: nil, meaningSynonyms: [])
        #expect(sut.studyMaterialMutationState == .idle)
        #expect(!sut.canDismissStudyMaterialEditorAfterSave)
        #expect(sut.studyMaterialError != nil)
        #expect(!sut.isStudyMaterialDraftLocked)
        #expect(materials.upsertedSubjectIDs == [151])
    }

    @Test func restoredEarlierAcceptanceCannotDismissFailedCurrentDraft() async throws {
        materials.materialsBySubjectID[151] = confirmedMaterial
        let store = InMemorySubjectStudyMaterialMutationStore()
        let sut = makeSUT(store: store)
        try #require(await sut.loadStudyMaterialEditor())
        let oldAttempt = pendingTransaction(subjectID: 151).attempt
        let oldResult = SubjectStudyMaterialMutationResult(payload: oldAttempt.payload, updatedAt: Date())
        try await store.saveTransaction(SubjectStudyMaterialMutationTransaction(
            attempt: oldAttempt, phase: .accepted(oldResult)
        ))
        materials.error = ConcurrencyReadError.unavailable
        await sut.saveStudyMaterial(meaningNote: "Unsaved draft", readingNote: nil, meaningSynonyms: [])
        #expect(sut.studyMaterialError != nil)
        #expect(!sut.canDismissStudyMaterialEditorAfterSave)
        #expect(materials.upsertedSubjectIDs.isEmpty)
    }

    @Test func acceptedResultSurvivesAcceptedLedgerWriteFailureWithoutReposting() async throws {
        materials.materialsBySubjectID[151] = confirmedMaterial
        let store = EditorFailAcceptedOnceStore()
        let sut = makeSUT(store: store)
        try #require(await sut.loadStudyMaterialEditor())
        await sut.saveStudyMaterial(meaningNote: "Accepted note", readingNote: nil, meaningSynonyms: [])
        guard case .acceptedPendingCleanup(let attempt, _) = sut.studyMaterialMutationState else {
            Issue.record("Accepted result must remain available for cleanup")
            return
        }
        #expect(try await store.loadTransaction()?.phase == .pending)
        await sut.retryStudyMaterialMutation()
        #expect(sut.studyMaterialMutationState == .succeeded(attempt))
        #expect(sut.studyMaterial?.meaningNote == "Accepted note")
        #expect(materials.upsertedSubjectIDs == [151])
        #expect(try await store.loadTransaction() == nil)
    }

    @Test func staleCancelCannotDeleteNewerPagesFrozenDraft() async throws {
        materials.materialsBySubjectID[151] = confirmedMaterial
        let transaction = pendingTransaction(subjectID: 151)
        let store = InMemorySubjectStudyMaterialMutationStore(transaction: SubjectStudyMaterialMutationTransaction(
            attempt: transaction.attempt, phase: .offline
        ))
        let coordinator = SubjectStudyMaterialSaveCoordinator()
        let first = makeSUT(store: store, coordinator: coordinator, writer: EditorRecordingWriter())
        let second = makeSUT(store: store, coordinator: coordinator, writer: EditorRecordingWriter())
        try #require(await first.loadStudyMaterialEditor())
        try #require(await second.loadStudyMaterialEditor())
        await second.cancelStudyMaterialMutation()
        await second.saveStudyMaterial(meaningNote: "New frozen draft", readingNote: nil, meaningSynonyms: [])
        let newer = try #require(try await store.loadTransaction())
        #expect(newer.attempt != transaction.attempt)
        await first.cancelStudyMaterialMutation()
        #expect(try await store.loadTransaction() == newer)
        #expect(first.studyMaterialMutationState == .offline(newer.attempt))
    }

    @Test func queuedRetryRevokedBeforeOwnershipLeavesFrozenEditUnsent() async throws {
        materials.materialsBySubjectID[151] = confirmedMaterial
        let attempt = pendingTransaction(subjectID: 151).attempt
        let transaction = SubjectStudyMaterialMutationTransaction(attempt: attempt, phase: .offline)
        let store = InMemorySubjectStudyMaterialMutationStore(transaction: transaction)
        let coordinator = SubjectStudyMaterialSaveCoordinator()
        let writer = EditorRecordingWriter(succeeds: true)
        let sut = makeSUT(store: store, coordinator: coordinator, writer: writer)
        try #require(await sut.loadStudyMaterialEditor())
        await coordinator.acquire()
        var allowed = true
        let retry = Task { await sut.retryStudyMaterialMutation(isAllowed: { allowed }) }
        for _ in 0..<100 where !sut.isStudyMaterialSaving { await Task.yield() }
        #expect(sut.isStudyMaterialSaving)
        allowed = false
        await coordinator.release()
        await retry.value
        #expect(await writer.attempts.isEmpty)
        #expect(try await store.loadTransaction() == transaction)
        #expect(sut.studyMaterialMutationState == .offline(attempt))
    }

    @Test func frozenSynonymRetryDoesNotOverwriteNewWebsiteEdits() async throws {
        materials.materialsBySubjectID[151] = confirmedMaterial
        let store = InMemorySubjectStudyMaterialMutationStore()
        let writer = EditorRecordingWriter()
        let sut = makeSUT(store: store, writer: writer)
        try #require(await sut.loadStudyMaterialEditor())
        #expect(await sut.saveStudySynonym(.add("Spot")) == false)
        let frozen = try #require(try await store.loadTransaction())
        #expect(frozen.phase == .offline)
        let remote = StudyMaterialSnapshot(
            subjectID: 151, meaningNote: "Website note", readingNote: nil,
            meaningSynonyms: ["Place", "Website synonym"], updatedAt: Date()
        )
        materials.materialOnSync = remote

        await sut.retryStudyMaterialMutation()

        #expect(await writer.attempts == [frozen.attempt])
        #expect(try await store.loadTransaction() == frozen)
        #expect(sut.studyMaterial == remote)
        #expect(sut.isStudyMaterialDraftLocked)
        #expect(sut.studyMaterialError != nil)
    }

    @Test func olderFrozenDraftWithNoBaselineDoesNotReplaceAnExistingRecord() async throws {
        materials.materialsBySubjectID[151] = confirmedMaterial
        let attempt = pendingTransaction(subjectID: 151).attempt
        let transaction = SubjectStudyMaterialMutationTransaction(attempt: attempt, phase: .offline)
        let store = InMemorySubjectStudyMaterialMutationStore(transaction: transaction)
        let writer = EditorRecordingWriter(succeeds: true)
        let sut = makeSUT(store: store, writer: writer)
        try #require(await sut.loadStudyMaterialEditor())

        await sut.retryStudyMaterialMutation()

        #expect(await writer.attempts.isEmpty)
        #expect(try await store.loadTransaction() == transaction)
        #expect(sut.studyMaterial == confirmedMaterial)
        #expect(sut.studyMaterialError != nil)
    }

    @Test func queuedSaveRevokedBeforeOwnershipDoesNotReadOrWrite() async throws {
        materials.materialsBySubjectID[151] = confirmedMaterial
        let coordinator = SubjectStudyMaterialSaveCoordinator()
        let sut = makeSUT(coordinator: coordinator)
        try #require(await sut.loadStudyMaterialEditor())
        await coordinator.acquire()
        var allowed = true
        let save = Task {
            await sut.saveStudyMaterial(
                meaningNote: "Draft", readingNote: nil, meaningSynonyms: [], isAllowed: { allowed }
            )
        }
        for _ in 0..<100 where !sut.isStudyMaterialSaving { await Task.yield() }
        #expect(sut.isStudyMaterialSaving)
        allowed = false
        await coordinator.release()
        await save.value
        #expect(materials.fetchedSubjectIDs == [151])
        #expect(materials.upsertedSubjectIDs.isEmpty)
        #expect(sut.studyMaterialError != nil)
    }

    @Test(arguments: ["", " \n", nil] as [String?])
    func unchangedWhitespaceNotesPreserveConcurrentSavedFields(emptyReading: String?) async throws {
        let original = StudyMaterialSnapshot(
            subjectID: 151, meaningNote: " old ", readingNote: emptyReading,
            meaningSynonyms: ["Original"], updatedAt: Date()
        )
        materials.materialsBySubjectID[151] = original
        let sut = makeSUT()
        try #require(await sut.loadStudyMaterialEditor())
        materials.materialsBySubjectID[151] = StudyMaterialSnapshot(
            subjectID: 151, meaningNote: "New meaning", readingNote: "New reading",
            meaningSynonyms: ["Fresh"], updatedAt: Date()
        )
        await sut.saveStudyMaterial(
            meaningNote: original.meaningNote, readingNote: original.readingNote, meaningSynonyms: ["Edited"]
        )
        #expect(sut.studyMaterial?.meaningNote == "New meaning")
        #expect(sut.studyMaterial?.readingNote == "New reading")
        #expect(sut.studyMaterial?.meaningSynonyms == ["Edited"])
    }

    @Test func unchangedSynonymWhitespaceAndDuplicatesPreserveConcurrentSynonyms() async throws {
        let original = StudyMaterialSnapshot(
            subjectID: 151, meaningNote: nil, readingNote: nil,
            meaningSynonyms: [" Place ", "place", ""], updatedAt: Date()
        )
        materials.materialsBySubjectID[151] = original
        let sut = makeSUT()
        try #require(await sut.loadStudyMaterialEditor())
        materials.materialsBySubjectID[151] = confirmedMaterial
        await sut.saveStudyMaterial(
            meaningNote: "Edited", readingNote: nil, meaningSynonyms: original.meaningSynonyms
        )
        #expect(sut.studyMaterial?.meaningNote == "Edited")
        #expect(sut.studyMaterial?.readingNote == confirmedMaterial.readingNote)
        #expect(sut.studyMaterial?.meaningSynonyms == confirmedMaterial.meaningSynonyms)
    }

    @Test func queuedRefreshCannotRedirectRetryToNewlyAdoptedAttempt() async throws {
        materials.materialsBySubjectID[151] = confirmedMaterial
        let original = pendingTransaction(subjectID: 151).attempt
        let store = InMemorySubjectStudyMaterialMutationStore(transaction: SubjectStudyMaterialMutationTransaction(
            attempt: original, phase: .offline
        ))
        let coordinator = SubjectStudyMaterialSaveCoordinator()
        let writer = EditorRecordingWriter()
        let sut = makeSUT(store: store, coordinator: coordinator, writer: writer)
        try #require(await sut.loadStudyMaterialEditor())
        await coordinator.acquire()
        var refresh: Task<Void, Never>?
        await withCheckedContinuation { started in
            refresh = Task {
                // On the main actor this continues to the coordinator await
                // before the resumed test can enqueue its Retry action.
                started.resume()
                await sut.retryStudyMaterial()
            }
        }
        let retry = Task { await sut.retryStudyMaterialMutation() }
        for _ in 0..<100 where !sut.isStudyMaterialSaving { await Task.yield() }
        #expect(sut.isStudyMaterialSaving)
        let newer = SubjectStudyMaterialMutationAttempt(
            id: "newer-attempt", payload: SubjectStudyMaterialMutationPayload(
                subjectID: 151, meaningNote: "New frozen change", readingNote: nil, meaningSynonyms: []
            ), createdAt: Date()
        )
        try await store.clearTransaction(id: original.id)
        try await store.saveTransaction(SubjectStudyMaterialMutationTransaction(attempt: newer, phase: .offline))
        await coordinator.release()
        await refresh?.value
        await retry.value
        #expect(sut.studyMaterialMutationState == .offline(newer))
        #expect(await writer.attempts.isEmpty)
        #expect(try await store.loadTransaction()?.attempt == newer)
    }

    @Test func adoptedFrozenChangeAndRetryLeaveSeparateEditorDraftIntact() async throws {
        materials.materialsBySubjectID[151] = confirmedMaterial
        let store = InMemorySubjectStudyMaterialMutationStore()
        let writer = EditorRecordingWriter(succeeds: true)
        let sut = makeSUT(store: store, writer: writer)
        try #require(await sut.loadStudyMaterialEditor())
        var draft = SubjectNotesEditorDraft(material: sut.studyMaterial)
        draft.meaningNote = "My unsaved draft"
        draft.readingNote = "My reading draft"
        let previous = pendingTransaction(subjectID: 151).attempt
        let frozen = SubjectStudyMaterialMutationAttempt(
            id: previous.id, payload: previous.payload, createdAt: previous.createdAt,
            originalPayload: SubjectStudyMaterialMutationResult(snapshot: confirmedMaterial).payload
        )
        try await store.saveTransaction(SubjectStudyMaterialMutationTransaction(attempt: frozen, phase: .offline))
        await sut.saveStudyMaterial(
            meaningNote: draft.meaningNote, readingNote: draft.readingNote,
            meaningSynonyms: draft.baseline.meaningSynonyms, baseline: draft.baseline
        )
        #expect(sut.studyMaterialMutationState == .offline(frozen))
        #expect(draft.differs(from: frozen, hasReadings: true))
        #expect(await writer.attempts.isEmpty)
        await sut.retryStudyMaterialMutation()
        #expect(await writer.attempts == [frozen])
        #expect(sut.studyMaterialMutationState == .succeeded(frozen))
        #expect(sut.studyMaterial?.meaningNote == frozen.payload.meaningNote)
        #expect(draft.meaningNote == "My unsaved draft")
        #expect(draft.readingNote == "My reading draft")
        #expect(draft.differs(from: frozen, hasReadings: true))
    }

    @Test func frozenClearedNotesDisplayEmptyWithoutRestoringConfirmedValues() {
        let cleared = SubjectStudyMaterialMutationPayload(
            subjectID: 151, meaningNote: nil, readingNote: nil, meaningSynonyms: []
        )
        let draft = SubjectNotesEditorDraft(material: confirmedMaterial, frozen: cleared)
        #expect(draft.meaningNote.isEmpty)
        #expect(draft.readingNote.isEmpty)
    }

    private var confirmedMaterial: StudyMaterialSnapshot {
        StudyMaterialSnapshot(
            subjectID: 151, meaningNote: "Confirmed meaning note", readingNote: "Confirmed reading note",
            meaningSynonyms: ["Place", "Location"], updatedAt: Date(timeIntervalSince1970: 1_800_000_000)
        )
    }

    private func pendingTransaction(subjectID: Int) -> SubjectStudyMaterialMutationTransaction {
        SubjectStudyMaterialMutationTransaction(attempt: SubjectStudyMaterialMutationAttempt(
            id: "original-attempt", payload: SubjectStudyMaterialMutationPayload(
                subjectID: subjectID, meaningNote: "Frozen note", readingNote: nil, meaningSynonyms: []
            ), createdAt: Date()
        ), phase: .pending)
    }

    private func makeSUT(
        store: any SubjectStudyMaterialMutationStoreProtocol = InMemorySubjectStudyMaterialMutationStore(),
        coordinator: SubjectStudyMaterialSaveCoordinator = SubjectStudyMaterialSaveCoordinator(),
        writer: (any SubjectStudyMaterialMutationWriterProtocol)? = nil
    ) -> SubjectDetailViewModel {
        let subjects = MockSubjectDetailRepository()
        subjects.subjectsByID[151] = SubjectSnapshot(
            id: 151, object: "vocabulary", characters: "所", slug: "place", level: 3,
            meanings: [MeaningSnapshot(meaning: "Place", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "ところ", primary: true, acceptedAnswer: true)]
        )
        return SubjectDetailViewModel(
            subjectID: 151, repository: subjects, relationsRepository: MockSubjectRelationsRepository(),
            studyMaterialRepository: materials, usagePatternRepository: MockUsagePatternRepository(),
            progressRepository: ConcurrencyProgressRepository(),
            studyMaterialMutationWriter: writer ?? RepositorySubjectStudyMaterialMutationGateway(repository: materials),
            studyMaterialMutationStore: store, studyMaterialSaveCoordinator: coordinator
        )
    }
}

private struct ConcurrencyProgressRepository: SubjectProgressRepositoryProtocol {
    func fetchAssignment(subjectID: Int) async throws -> AssignmentSnapshot? { nil }
}

private enum ConcurrencyReadError: Error { case unavailable }

private actor EditorFailAcceptedOnceStore: SubjectStudyMaterialMutationStoreProtocol {
    private var transaction: SubjectStudyMaterialMutationTransaction?
    private var shouldFail = true

    func loadTransaction() async throws -> SubjectStudyMaterialMutationTransaction? { transaction }

    func saveTransaction(_ value: SubjectStudyMaterialMutationTransaction) async throws {
        if case .accepted = value.phase, shouldFail {
            shouldFail = false
            throw ConcurrencyReadError.unavailable
        }
        transaction = value
    }

    func clearTransaction(id: String) async throws { transaction = nil }
}

private actor EditorRecordingWriter: SubjectStudyMaterialMutationWriterProtocol {
    private(set) var attempts: [SubjectStudyMaterialMutationAttempt] = []
    private let succeeds: Bool

    init(succeeds: Bool = false) { self.succeeds = succeeds }

    func submitStudyMaterialMutation(
        _ attempt: SubjectStudyMaterialMutationAttempt
    ) async throws -> SubjectStudyMaterialMutationResult {
        attempts.append(attempt)
        if succeeds { return SubjectStudyMaterialMutationResult(payload: attempt.payload, updatedAt: Date()) }
        throw SubjectStudyMaterialMutationError.requestNotSent
    }
}

#endif
