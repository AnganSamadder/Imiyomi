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
        let first = makeSUT(store: store, coordinator: coordinator, writer: EditorUnsentWriter())
        let second = makeSUT(store: store, coordinator: coordinator, writer: EditorUnsentWriter())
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

private actor EditorUnsentWriter: SubjectStudyMaterialMutationWriterProtocol {
    func submitStudyMaterialMutation(
        _ attempt: SubjectStudyMaterialMutationAttempt
    ) async throws -> SubjectStudyMaterialMutationResult {
        throw SubjectStudyMaterialMutationError.requestNotSent
    }
}

#endif
