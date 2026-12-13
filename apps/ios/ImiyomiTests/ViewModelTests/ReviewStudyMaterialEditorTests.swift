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

    @Test func inlineEditsPreserveNewerNotesAndSynonymsAndSkipDuplicateWrites() async throws {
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
        #expect(await olderPage.saveStudySynonym(.add("  Spot  ")))
        #expect(await newerPage.saveStudySynonym(.add("SPOT")))
        #expect(materials.upsertedSubjectIDs == [151, 151])
        #expect(newerPage.studyMaterial?.meaningSynonyms == ["Place", "Location", "Spot"])

        #expect(await olderPage.saveStudySynonym(.remove("location")))
        let saved = try #require(materials.materialsBySubjectID[151])
        #expect(saved.meaningNote == "Fresh meaning note")
        #expect(saved.readingNote == "Fresh reading note")
        #expect(saved.meaningSynonyms == ["Place", "Spot"])
        #expect(materials.upsertedSubjectIDs == [151, 151, 151])
    }

    @Test func inlineAddPreservesWebsiteEditsWhenLocalMaterialIsOlder() async throws {
        materials.materialsBySubjectID[151] = confirmedMaterial
        let sut = makeSUT()
        try #require(await sut.loadStudyMaterialEditor())
        materials.materialOnSync = StudyMaterialSnapshot(
            subjectID: 151, meaningNote: "Website meaning note", readingNote: "Website reading note",
            meaningSynonyms: ["Place", "Website synonym"], updatedAt: now
        )

        #expect(await sut.saveStudySynonym(.add("Spot")))

        let saved = try #require(materials.materialsBySubjectID[151])
        #expect(saved.meaningNote == "Website meaning note")
        #expect(saved.readingNote == "Website reading note")
        #expect(saved.meaningSynonyms == ["Place", "Website synonym", "Spot"])
    }

    @Test func openDraftKeepsItsBaselineWhenMaterialRefreshes() async throws {
        materials.materialsBySubjectID[151] = confirmedMaterial
        let sut = makeSUT()
        try #require(await sut.loadStudyMaterialEditor())
        let baseline = SubjectStudyMaterialEditBaseline(material: sut.studyMaterial)
        materials.materialsBySubjectID[151] = StudyMaterialSnapshot(
            subjectID: 151, meaningNote: "Saved in nested page", readingNote: "Newest reading",
            meaningSynonyms: ["Place", "Location"], updatedAt: now
        )
        await sut.retryStudyMaterial()
        await sut.saveStudyMaterial(
            meaningNote: confirmedMaterial.meaningNote,
            readingNote: confirmedMaterial.readingNote,
            meaningSynonyms: ["Draft synonym"], baseline: baseline
        )
        #expect(sut.studyMaterial?.meaningNote == "Saved in nested page")
        #expect(sut.studyMaterial?.readingNote == "Newest reading")
        #expect(sut.studyMaterial?.meaningSynonyms == ["Draft synonym"])
    }

    @Test func explicitlyClearedFieldDoesNotEraseOtherFreshFields() async throws {
        materials.materialsBySubjectID[151] = confirmedMaterial
        let sut = makeSUT()
        try #require(await sut.loadStudyMaterialEditor())
        materials.materialsBySubjectID[151] = StudyMaterialSnapshot(
            subjectID: 151, meaningNote: "Fresh meaning", readingNote: "Fresh reading",
            meaningSynonyms: ["Fresh synonym"], updatedAt: now
        )
        await sut.saveStudyMaterial(
            meaningNote: nil, readingNote: confirmedMaterial.readingNote,
            meaningSynonyms: confirmedMaterial.meaningSynonyms
        )
        #expect(sut.studyMaterial?.meaningNote == nil)
        #expect(sut.studyMaterial?.readingNote == "Fresh reading")
        #expect(sut.studyMaterial?.meaningSynonyms == ["Fresh synonym"])
    }

    @Test func recursiveSavesWaitForFreshStateAndLockPendingEditors() async throws {
        let repository = EditorHeldMaterialRepository(material: confirmedMaterial)
        let coordinator = SubjectStudyMaterialSaveCoordinator()
        let first = makeSUT(materialRepository: repository, coordinator: coordinator)
        let second = makeSUT(materialRepository: repository, coordinator: coordinator)
        try #require(await first.loadStudyMaterialEditor())
        try #require(await second.loadStudyMaterialEditor())
        let firstSave = Task {
            await first.saveStudyMaterial(
                meaningNote: "Saved first", readingNote: confirmedMaterial.readingNote,
                meaningSynonyms: confirmedMaterial.meaningSynonyms
            )
        }
        await repository.waitForFirstWrite()
        #expect(first.isStudyMaterialDraftLocked)
        let secondSave = Task {
            await second.saveStudyMaterial(
                meaningNote: confirmedMaterial.meaningNote, readingNote: confirmedMaterial.readingNote,
                meaningSynonyms: ["Saved second"]
            )
        }
        for _ in 0..<100 where !second.isStudyMaterialSaving { await Task.yield() }
        #expect(second.isStudyMaterialSaving)
        #expect(second.isStudyMaterialDraftLocked)
        #expect(repository.writeCount == 1)
        repository.finishFirstWrite()
        await firstSave.value
        await secondSave.value
        #expect(repository.writeCount == 2)
        #expect(repository.material.meaningNote == "Saved first")
        #expect(repository.material.meaningSynonyms == ["Saved second"])
        #expect(!first.isStudyMaterialDraftLocked)
        #expect(!second.isStudyMaterialDraftLocked)
    }

    @Test func deniedEditKeepsFrozenDraftUntilExplicitRetry() async throws {
        let repository = EditorHeldMaterialRepository(material: confirmedMaterial)
        repository.writeError = WaniKaniAccessDenial.updateStudyMaterials
        let store = InMemorySubjectStudyMaterialMutationStore()
        let editor = makeSUT(store: store, materialRepository: repository)
        try #require(await editor.loadStudyMaterialEditor())
        await editor.saveStudyMaterial(meaningNote: "Draft", readingNote: nil, meaningSynonyms: ["Spot"])
        #expect(editor.studyMaterial == confirmedMaterial)
        #expect(!editor.canDismissStudyMaterialEditorAfterSave)
        let reopened = makeSUT(store: store, materialRepository: repository)
        try #require(await reopened.loadStudyMaterialEditor())
        guard case .retryable(let attempt, let message) = reopened.studyMaterialMutationState else {
            Issue.record("A denied edit must remain available to retry or cancel")
            return
        }
        #expect(message.contains("Manage API Tokens"))
        #expect(reopened.canRetryStudyMaterialMutation)
        #expect(reopened.canCancelStudyMaterialMutation)
        #expect(attempt.payload.meaningNote == "Draft")
        #expect(attempt.payload.meaningSynonyms == ["Spot"])
        #expect(repository.writeCount == 1)
        repository.writeError = nil
        await reopened.retryStudyMaterialMutation()
        #expect(repository.writeCount == 2)
        #expect(reopened.studyMaterialMutationState == .succeeded(attempt))
        #expect(try await store.loadTransaction() == nil)
    }

    @Test func deniedStatusReadCannotUnlockAnUnconfirmedEdit() async throws {
        materials.materialsBySubjectID[151] = confirmedMaterial
        let transaction = pendingTransaction(subjectID: 151)
        let store = InMemorySubjectStudyMaterialMutationStore(transaction: transaction)
        let editor = makeSUT(store: store)
        try #require(await editor.loadStudyMaterialEditor())
        materials.error = WaniKaniAccessDenial.readStudyMaterials
        await editor.reconcileStudyMaterialMutation()
        #expect(editor.studyMaterialMutationState == .ambiguous(transaction.attempt))
        #expect(editor.studyMaterialError == WaniKaniAccessDenial.readStudyMaterials.localizedDescription)
        #expect(!editor.canRetryStudyMaterialMutation)
        #expect(!editor.canCancelStudyMaterialMutation)
        #expect(materials.upsertedSubjectIDs.isEmpty)
    }

    @Test func failedFreshReadDoesNotSubmitStaleMaterial() async throws {
        materials.materialsBySubjectID[151] = confirmedMaterial
        let sut = makeSUT()
        try #require(await sut.loadStudyMaterialEditor())
        materials.error = EditorReadError.unavailable
        await sut.saveStudyMaterial(meaningNote: "Draft", readingNote: nil, meaningSynonyms: [])
        #expect(materials.upsertedSubjectIDs.isEmpty)
        #expect(sut.studyMaterialError != nil)
        #expect(sut.studyMaterial == confirmedMaterial)
        #expect(!sut.isStudyMaterialDraftLocked)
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
        materialRepository: (any StudyMaterialRepositoryProtocol)? = nil,
        coordinator: SubjectStudyMaterialSaveCoordinator = SubjectStudyMaterialSaveCoordinator()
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
            studyMaterialMutationStore: store,
            studyMaterialMutationReconciler: RepositorySubjectStudyMaterialMutationGateway(repository: editorMaterials),
            studyMaterialSaveCoordinator: coordinator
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

@MainActor
private final class EditorHeldMaterialRepository: StudyMaterialRepositoryProtocol {
    var material: StudyMaterialSnapshot
    var writeError: Error?
    private(set) var writeCount = 0
    private var heldWrite: CheckedContinuation<Void, Never>?
    private var writeStarted: CheckedContinuation<Void, Never>?

    init(material: StudyMaterialSnapshot) { self.material = material }

    func waitForFirstWrite() async {
        if writeCount == 0 { await withCheckedContinuation { writeStarted = $0 } }
    }

    func finishFirstWrite() { heldWrite?.resume(); heldWrite = nil }

    func fetchStudyMaterial(subjectID: Int) async throws -> StudyMaterialSnapshot? { material }
    func syncStudyMaterials(subjectIDs: [Int]?) async throws {}

    func upsertStudyMaterial(
        subjectID: Int, meaningNote: String?, readingNote: String?, meaningSynonyms: [String]
    ) async throws -> StudyMaterialSnapshot {
        writeCount += 1
        if let writeError { throw writeError }
        if writeCount == 1 {
            await withCheckedContinuation { continuation in
                heldWrite = continuation
                writeStarted?.resume()
                writeStarted = nil
            }
        }
        material = StudyMaterialSnapshot(
            subjectID: subjectID, meaningNote: meaningNote, readingNote: readingNote,
            meaningSynonyms: meaningSynonyms, updatedAt: Date()
        )
        return material
    }
}
