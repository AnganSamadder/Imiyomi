import Foundation
import Testing
import WaniKaniCore
@testable import WaniKani

@MainActor
struct ReviewStudyMaterialEditorTests {
    private let subjects = MockSubjectDetailRepository()
    private let relations = MockSubjectRelationsRepository()
    private let materials = MockStudyMaterialRepository()
    private let patterns = MockUsagePatternRepository()
    private let ancillary = EditorAncillaryRepository()
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func loadEditorPreservesConfirmedNotesAndSynonymsWithoutAncillaryLoads() async throws {
        let confirmed = confirmedMaterial
        materials.materialsBySubjectID[151] = confirmed
        let sut = makeSUT()

        try #require(await sut.loadStudyMaterialEditor())

        #expect(sut.state == .loaded)
        #expect(sut.subject?.id == 151)
        #expect(sut.studyMaterial == confirmed)
        #expect(sut.studyMaterialError == nil)
        #expect(sut.isStudyMaterialLoading == false)
        #expect(subjects.fetchSubjectDetailCalls == [151])
        #expect(materials.fetchedSubjectIDs == [151])
        #expect(materials.syncCallCount == 0)
        #expect(materials.upsertedSubjectIDs.isEmpty)
        #expect(relations.fetchSubjectDetailsCalls.isEmpty)
        #expect(patterns.fetchedSubjectIDs.isEmpty)
        #expect(await ancillary.calls.isEmpty)
    }

    @Test func loadEditorAllowsFreshSubjectWithoutStudyMaterial() async throws {
        let sut = makeSUT()

        try #require(await sut.loadStudyMaterialEditor())

        #expect(sut.state == .loaded)
        #expect(sut.studyMaterial == nil)
        #expect(sut.studyMaterialError == nil)
        #expect(sut.isStudyMaterialDraftLocked == false)
        #expect(sut.frozenStudyMaterialPayload == nil)
        #expect(materials.fetchedSubjectIDs == [151, 151])
        #expect(materials.syncCallCount == 1)
        #expect(materials.upsertedSubjectIDs.isEmpty)
    }

    @Test func loadEditorRefusesFailedReadAndAllowsExplicitRetry() async throws {
        materials.error = EditorReadError.unavailable
        let sut = makeSUT()

        #expect(await sut.loadStudyMaterialEditor() == false)
        #expect(sut.state == .failed("Your saved notes and synonyms could not be loaded."))
        #expect(sut.studyMaterialError != nil)
        #expect(sut.isStudyMaterialLoading == false)
        #expect(sut.studyMaterial == nil)
        #expect(materials.upsertedSubjectIDs.isEmpty)

        materials.error = nil
        let confirmed = confirmedMaterial
        materials.materialsBySubjectID[151] = confirmed

        try #require(await sut.loadStudyMaterialEditor())

        #expect(sut.state == .loaded)
        #expect(sut.studyMaterial == confirmed)
        #expect(sut.studyMaterialError == nil)
        #expect(subjects.fetchSubjectDetailCalls == [151, 151])
        #expect(materials.syncCallCount == 0)
        #expect(materials.upsertedSubjectIDs.isEmpty)
    }

    @Test func loadEditorRestoresPendingAttemptAsAmbiguousAndLocksFrozenDraft() async throws {
        let confirmed = confirmedMaterial
        materials.materialsBySubjectID[151] = confirmed
        let attempt = SubjectStudyMaterialMutationAttempt(
            id: "review-editor-frozen-attempt",
            payload: SubjectStudyMaterialMutationPayload(
                subjectID: 151,
                meaningNote: "Frozen meaning note",
                readingNote: "Frozen reading note",
                meaningSynonyms: ["Frozen synonym"]
            ),
            createdAt: now
        )
        let store = InMemorySubjectStudyMaterialMutationStore(
            transaction: SubjectStudyMaterialMutationTransaction(attempt: attempt, phase: .pending)
        )
        let sut = makeSUT(store: store)

        try #require(await sut.loadStudyMaterialEditor())

        #expect(sut.studyMaterial == confirmed)
        #expect(sut.studyMaterialMutationState == .ambiguous(attempt))
        #expect(sut.isStudyMaterialDraftLocked)
        #expect(sut.frozenStudyMaterialPayload == attempt.payload)
        #expect(sut.canRetryStudyMaterialMutation == false)
        #expect(try await store.loadTransaction()
            == SubjectStudyMaterialMutationTransaction(attempt: attempt, phase: .ambiguous))

        await sut.saveStudyMaterial(
            meaningNote: "Must not replace the frozen attempt",
            readingNote: nil,
            meaningSynonyms: []
        )

        #expect(sut.studyMaterialMutationState == .ambiguous(attempt))
        #expect(sut.frozenStudyMaterialPayload == attempt.payload)
        #expect(materials.upsertedSubjectIDs.isEmpty)
        #expect(try await store.loadTransaction()
            == SubjectStudyMaterialMutationTransaction(attempt: attempt, phase: .ambiguous))
    }

    @Test func loadEditorRejectsLedgerForAnotherSubjectWithoutWriting() async throws {
        materials.materialsBySubjectID[151] = confirmedMaterial
        let transaction = pendingTransaction(subjectID: 152)
        let store = InMemorySubjectStudyMaterialMutationStore(transaction: transaction)
        let sut = makeSUT(store: store)

        #expect(await sut.loadStudyMaterialEditor() == false)
        #expect(sut.state == .failed("Your saved changes could not be verified."))
        #expect(sut.studyMaterialMutationState == .corruptLedger)
        #expect(materials.upsertedSubjectIDs.isEmpty)
        #expect(try await store.loadTransaction() == transaction)
    }

    @Test func loadEditorRevokedDuringFirstReadSuppressesSyncFetchAndLedgerRestore() async throws {
        let revokingMaterials = EditorRevokingMaterialRepository()
        let transaction = pendingTransaction(subjectID: 151)
        let store = InMemorySubjectStudyMaterialMutationStore(transaction: transaction)
        let sut = makeSUT(store: store, materialRepository: revokingMaterials)

        #expect(await sut.loadStudyMaterialEditor(isAllowed: { revokingMaterials.isAllowed }) == false)
        #expect(revokingMaterials.calls == ["fetch"])
        #expect(sut.state == .idle)
        #expect(sut.studyMaterial == nil)
        #expect(sut.studyMaterialMutationState == .idle)
        #expect(try await store.loadTransaction() == transaction)
    }

    @Test func staleRecursivePagePreservesNotesSavedByAnotherPage() async throws {
        materials.materialsBySubjectID[151] = confirmedMaterial
        let olderPage = makeSUT()
        let newerPage = makeSUT()
        try #require(await olderPage.loadStudyMaterialEditor())
        try #require(await newerPage.loadStudyMaterialEditor())

        await newerPage.saveStudyMaterial(
            meaningNote: "Fresh meaning note",
            readingNote: "Fresh reading note",
            meaningSynonyms: ["Place", "Location"]
        )
        // This page edits only synonyms; its unedited notes are an older snapshot.
        await olderPage.saveStudyMaterial(
            meaningNote: confirmedMaterial.meaningNote,
            readingNote: confirmedMaterial.readingNote,
            meaningSynonyms: ["Place", "Location", "Spot"]
        )

        let saved = try #require(materials.materialsBySubjectID[151])
        #expect(saved.meaningNote == "Fresh meaning note")
        #expect(saved.readingNote == "Fresh reading note")
        #expect(saved.meaningSynonyms == ["Place", "Location", "Spot"])
    }

    private func pendingTransaction(subjectID: Int) -> SubjectStudyMaterialMutationTransaction {
        SubjectStudyMaterialMutationTransaction(attempt: SubjectStudyMaterialMutationAttempt(
            id: "review-editor-pending",
            payload: SubjectStudyMaterialMutationPayload(
                subjectID: subjectID, meaningNote: "Frozen", readingNote: nil, meaningSynonyms: []
            ), createdAt: now
        ), phase: .pending)
    }

    private var confirmedMaterial: StudyMaterialSnapshot {
        StudyMaterialSnapshot(
            subjectID: 151,
            meaningNote: "Confirmed meaning note",
            readingNote: "Confirmed reading note",
            meaningSynonyms: ["Place", "Location"],
            updatedAt: now
        )
    }

    private func makeSUT(
        store: any SubjectStudyMaterialMutationStoreProtocol = InMemorySubjectStudyMaterialMutationStore(),
        materialRepository: (any StudyMaterialRepositoryProtocol)? = nil
    ) -> SubjectDetailViewModel {
        let editorMaterials: any StudyMaterialRepositoryProtocol = materialRepository ?? materials
        subjects.subjectsByID[151] = SubjectSnapshot(
            id: 151, object: "vocabulary", characters: "所", slug: "place", level: 3,
            meanings: [MeaningSnapshot(meaning: "Place", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "ところ", primary: true, acceptedAnswer: true)],
            componentSubjectIDs: [1], amalgamationSubjectIDs: [2], visuallySimilarSubjectIDs: [3]
        )
        return SubjectDetailViewModel(
            subjectID: 151,
            repository: subjects,
            catalogRepository: ancillary,
            relationsRepository: relations,
            studyMaterialRepository: editorMaterials,
            usagePatternRepository: patterns,
            progressRepository: ancillary,
            statisticsRepository: ancillary,
            studyMaterialMutationWriter: RepositorySubjectStudyMaterialMutationGateway(repository: editorMaterials),
            studyMaterialMutationStore: store
        )
    }
}

private enum EditorReadError: Error {
    case unavailable
}

@MainActor
private final class EditorRevokingMaterialRepository: StudyMaterialRepositoryProtocol {
    private(set) var isAllowed = true
    private(set) var calls: [String] = []

    func fetchStudyMaterial(subjectID: Int) async throws -> StudyMaterialSnapshot? {
        calls.append("fetch")
        isAllowed = false
        return nil
    }

    func syncStudyMaterials(subjectIDs: [Int]?) async throws { calls.append("sync") }

    func upsertStudyMaterial(
        subjectID: Int, meaningNote: String?, readingNote: String?, meaningSynonyms: [String]
    ) async throws -> StudyMaterialSnapshot {
        calls.append("write")
        throw EditorReadError.unavailable
    }
}

private actor EditorAncillaryRepository: SubjectCatalogRepositoryProtocol,
    SubjectProgressRepositoryProtocol, SubjectStatisticsRepositoryProtocol {
    private(set) var calls: [String] = []

    func fetchSubjects(level: Int?) async throws -> [SubjectSnapshot] {
        calls.append("catalog")
        return []
    }

    func fetchLastSuccessfulSyncDate() async -> Date? {
        calls.append("syncDate")
        return nil
    }

    func fetchAssignment(subjectID: Int) async throws -> AssignmentSnapshot? {
        calls.append("progress")
        return nil
    }

    func fetchReviewStatistic(subjectID: Int) async throws -> ReviewStatisticData? {
        calls.append("statistics")
        return nil
    }
}
