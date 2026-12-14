import Foundation
import Testing
import WaniKaniCore
@testable import WaniKani

@MainActor
struct LessonSessionRetirementTests {
    @Test(arguments: [false, true])
    func pickerCompletionAndErrorCannotRepopulateRetiredEngine(fails: Bool) async {
        let repository = RetirementLessonRepository()
        let sut = makeEngine(repository)
        await sut.load()
        let gate = LessonTestGate<[LessonQueueItemSnapshot]>()
        repository.picker = gate
        let task = Task { await sut.loadLessonPicker() }
        await gate.waitUntilStarted()
        #expect(sut.isLessonPickerLoading)
        sut.retire()
        gate.release(fails ? .failure(RetirementFailure.held) : .success(repository.queue))
        await task.value
        #expect(sut.lessonPickerGroups.isEmpty)
        #expect(sut.lessonPickerLevelGroups.isEmpty)
        #expect(sut.lessonPickerError == nil)
        #expect(!sut.isLessonPickerLoading)
        #expect(sut.state == .idle)
    }

    @Test(arguments: [false, true])
    func sameSubjectMaterialSaveCannotPublishAfterRetirement(fails: Bool) async {
        let repository = RetirementLessonRepository()
        let material = RetirementMaterialRepository()
        let sut = makeEngine(repository, material: material)
        await sut.load()
        let gate = LessonTestGate<StudyMaterialSnapshot>()
        material.save = gate
        let task = Task { await sut.saveStudyMaterial(meaningNote: "old synthetic note", readingNote: nil, meaningSynonyms: []) }
        await gate.waitUntilStarted()
        #expect(sut.isStudyMaterialSaving)
        sut.retire()
        gate.release(fails ? .failure(RetirementFailure.held) : .success(material.snapshot))
        await task.value
        #expect(sut.studyMaterial == nil)
        #expect(sut.studyMaterialError == nil)
        #expect(!sut.isStudyMaterialSaving)
        #expect(sut.state == .idle)
    }

    enum LoadBoundary: CaseIterable { case settings, queue, persistedSession, related, usage, material }

    @Test(arguments: LoadBoundary.allCases, [false, true])
    func everyInitialReadContinuationIsRetired(boundary: LoadBoundary, fails: Bool) async {
        let repository = RetirementLessonRepository()
        let material = RetirementMaterialRepository()
        let usage = RetirementUsageRepository()
        let gate = LessonTestGate<Void>()
        switch boundary {
        case .settings: repository.settingsHold = gate
        case .queue: repository.queueHold = gate
        case .persistedSession: repository.loadHold = gate
        case .related: repository.relatedHold = gate
        case .usage: usage.hold = gate; repository.object = "vocabulary"
        case .material: material.loadHold = gate
        }
        let sut = LessonSessionViewModel(repository: repository, studyMaterialRepository: material,
            usagePatternRepository: usage)
        let task = Task { await sut.load() }
        await gate.waitUntilStarted()
        sut.retire()
        gate.release(fails ? .failure(RetirementFailure.held) : .success(()))
        await task.value
        #expect(sut.state == .idle)
        #expect(sut.currentSubject == nil)
        #expect(sut.studyMaterial == nil)
        #expect(sut.studyMaterialError == nil)
        #expect(sut.usagePatterns.isEmpty)
        #expect(sut.relatedComponentsState.status == .idle)
        #expect(!sut.isStudyNavigationInFlight)
        #expect(!sut.isStudyMaterialLoading)
        #expect(repository.completed == 0)
    }

    @Test(arguments: [false, true])
    func persistedCompletionIntentCannotDispatchStartAfterRetirement(fails: Bool) async {
        let repository = RetirementLessonRepository()
        let sut = makeEngine(repository)
        await prepareCorrectAnswer(sut)
        let gate = LessonTestGate<Void>()
        repository.persistHold = gate
        let task = Task { await sut.continueAfterCorrectAnswer() }
        await gate.waitUntilStarted()
        sut.retire()
        gate.release(fails ? .failure(RetirementFailure.held) : .success(()))
        await task.value
        #expect(repository.completed == 0)
        #expect(sut.state == .idle)
        #expect(!sut.isSubmitting)
        #expect(sut.sessionPersistenceRecovery == nil)
    }

    @Test(arguments: [false, true])
    func reminderChangeRequiresConfirmedLessonStart(fails: Bool) async {
        let repository = RetirementLessonRepository()
        repository.completeError = fails
        let sut = makeEngine(repository)
        var confirmedChanges = 0
        sut.onConfirmedStudyChange = { confirmedChanges += 1 }
        await prepareCorrectAnswer(sut)
        #expect(confirmedChanges == 0)
        await sut.continueAfterCorrectAnswer()
        #expect(repository.completed == 1)
        #expect(confirmedChanges == (fails ? 0 : 1))
    }

    @Test(arguments: [false, true])
    func dispatchedStartCompletionCannotAdvanceOrRewriteAfterRetirement(fails: Bool) async {
        let repository = RetirementLessonRepository()
        let sut = makeEngine(repository)
        var confirmedChanges = 0
        sut.onConfirmedStudyChange = { confirmedChanges += 1 }
        await prepareCorrectAnswer(sut)
        let gate = LessonTestGate<Void>()
        repository.completeHold = gate
        let task = Task { await sut.continueAfterCorrectAnswer() }
        await gate.waitUntilStarted()
        let writesBeforeRetirement = repository.persistCalls
        let retained = repository.session
        sut.retire()
        gate.release(fails ? .failure(RetirementFailure.held) : .success(()))
        await task.value
        #expect(repository.completed == 1) // An already dispatched request cannot be retracted.
        #expect(repository.persistCalls == writesBeforeRetirement)
        #expect(repository.discardCalls == 0)
        #expect(repository.session == retained)
        #expect(sut.state == .idle)
        #expect(sut.feedback == .none)
        #expect(!sut.isSubmitting)
        #expect(confirmedChanges == 0)
    }

    enum ReconciliationResult: CaseIterable { case started, notStarted, failure }

    @Test(arguments: ReconciliationResult.allCases)
    func reconciliationCannotPublishOrPersistAfterRetirement(result: ReconciliationResult) async {
        let repository = RetirementLessonRepository()
        let sut = makeEngine(repository)
        await prepareCorrectAnswer(sut)
        repository.completeError = true
        await sut.continueAfterCorrectAnswer()
        let gate = LessonTestGate<LessonCompletionReconciliation>()
        repository.reconcileHold = gate
        let task = Task { await sut.retryPendingCompletion() }
        await gate.waitUntilStarted()
        let writes = repository.persistCalls
        sut.retire()
        switch result {
        case .started: gate.release(.success(.confirmedStarted))
        case .notStarted: gate.release(.success(.confirmedNotStarted))
        case .failure: gate.release(.failure(RetirementFailure.held))
        }
        await task.value
        #expect(repository.persistCalls == writes)
        #expect(repository.discardCalls == 0)
        #expect(sut.state == .idle)
        #expect(sut.feedback == .none)
        #expect(!sut.isSubmitting)
    }

    @Test
    func queuedPersistenceChecksRetirementAfterItsPredecessor() async {
        let repository = RetirementLessonRepository()
        let sut = makeEngine(repository)
        await sut.load()
        _ = await sut.startQuiz()
        let gate = LessonTestGate<Void>()
        repository.persistHold = gate
        let first = Task { await sut.persistDraftAnswer() }
        await gate.waitUntilStarted()
        let entered = LessonTestSignal()
        let second = Task {
            entered.signal()
            await sut.persistDraftAnswer()
        }
        await entered.wait()
        let calls = repository.persistCalls
        sut.retire()
        gate.release(.success(()))
        await first.value
        await second.value
        #expect(repository.persistCalls == calls)
        #expect(sut.state == .idle)
        #expect(sut.sessionPersistenceRecovery == nil)
    }

    @Test(arguments: [false, true])
    func quarantineResetCannotReloadOrPublishFailureAfterRetirement(fails: Bool) async {
        let repository = RetirementLessonRepository()
        repository.loadError = .corruptedSessionQuarantined
        let sut = makeEngine(repository)
        await sut.load()
        let gate = LessonTestGate<Void>()
        repository.resetHold = gate
        let task = Task { await sut.recoverSessionPersistence() }
        await gate.waitUntilStarted()
        let reads = repository.queueCalls
        sut.retire()
        gate.release(fails ? .failure(RetirementFailure.held) : .success(()))
        await task.value
        #expect(repository.queueCalls == reads)
        #expect(sut.state == .idle)
    }

    @Test(arguments: [false, true], [false, true])
    func missingMaterialSyncAndSecondReadRespectRetirement(secondRead: Bool, fails: Bool) async {
        let repository = RetirementLessonRepository()
        let material = RetirementMaterialRepository()
        material.missingInitially = true
        let gate = LessonTestGate<Void>()
        if secondRead { material.secondReadHold = gate }
        else { material.syncHold = gate }
        let sut = makeEngine(repository, material: material)
        let task = Task { await sut.load() }
        await gate.waitUntilStarted()
        let reads = material.reads
        sut.retire()
        gate.release(fails ? .failure(RetirementFailure.held) : .success(()))
        await task.value
        #expect(material.reads == reads)
        #expect(sut.studyMaterial == nil)
        #expect(sut.studyMaterialError == nil)
        #expect(!sut.isStudyMaterialLoading)
        #expect(sut.state == .idle)
    }

    private func makeEngine(_ repository: RetirementLessonRepository,
                            material: RetirementMaterialRepository? = nil) -> LessonSessionViewModel {
        LessonSessionViewModel(repository: repository, studyMaterialRepository: material ?? RetirementMaterialRepository(),
                               usagePatternRepository: EmptyUsagePatternRepository())
    }
    private func prepareCorrectAnswer(_ sut: LessonSessionViewModel) async {
        await sut.load()
        #expect(await sut.startQuiz() == .beganQuiz)
        sut.userAnswer = "One"
        await sut.submitCurrentAnswer()
        #expect(sut.feedback == .correct)
    }
}

/// Deliberately ignores task cancellation so tests exercise the owner's late-result
/// checks instead of relying on cooperative mocks. Every wait is explicitly released.
@MainActor
final class LessonTestGate<Value: Sendable> {
    private var continuation: CheckedContinuation<Value, Error>?
    private let started = LessonTestSignal()
    func wait() async throws -> Value {
        try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            started.signal()
        }
    }
    func waitUntilStarted() async { await started.wait() }
    func release(_ result: Result<Value, Error>) {
        let continuation = continuation
        self.continuation = nil
        continuation?.resume(with: result)
    }
}

@MainActor
final class LessonTestSignal {
    private var signaled = false
    private var waiters: [CheckedContinuation<Void, Never>] = []
    func signal() {
        signaled = true
        let ready = waiters
        waiters = []
        for waiter in ready { waiter.resume() }
    }
    func wait() async {
        if signaled { return }
        await withCheckedContinuation { waiters.append($0) }
    }
}

private enum RetirementFailure: Error { case held }

@MainActor
private final class RetirementLessonRepository: LessonSessionRepositoryProtocol {
    var object = "radical"
    var subject: SubjectSnapshot { SubjectSnapshot(id: 101, object: object, characters: "一", slug: "one", level: 1,
        meanings: [.init(meaning: "One", primary: true, acceptedAnswer: true)], readings: [],
        amalgamationSubjectIDs: [102]) }
    var queue: [LessonQueueItemSnapshot] { [.init(assignmentID: 201, subject: subject)] }
    var session: LessonSessionSnapshot?
    var picker: LessonTestGate<[LessonQueueItemSnapshot]>?
    var settingsHold: LessonTestGate<Void>?
    var queueHold: LessonTestGate<Void>?
    var loadHold: LessonTestGate<Void>?
    var relatedHold: LessonTestGate<Void>?
    var persistHold: LessonTestGate<Void>?
    var completeHold: LessonTestGate<Void>?
    var reconcileHold: LessonTestGate<LessonCompletionReconciliation>?
    var resetHold: LessonTestGate<Void>?
    var loadError: LessonSessionPersistenceError?
    var completeError = false
    var persistCalls = 0
    var discardCalls = 0
    var completed = 0
    var queueCalls = 0
    func fetchStudySettings() async -> StudySettingsSnapshot {
        if let settingsHold { _ = try? await settingsHold.wait() }
        return StudySettingsSnapshot(autoplayAudio: false, lessonBatchSize: 5, undoButtonEnabled: true, lastSyncDate: nil)
    }
    func fetchLessonQueue() async throws -> [LessonQueueItemSnapshot] {
        queueCalls += 1
        if let queueHold { try await queueHold.wait() }
        return queue
    }
    func fetchAvailableLessonQueue() async throws -> [LessonQueueItemSnapshot] {
        if let picker { return try await picker.wait() }
        return queue
    }
    func fetchRelatedSubjects(ids: [Int]) async throws -> [SubjectSnapshot] {
        if let relatedHold { try await relatedHold.wait() }
        return []
    }
    func fetchLessonSession() async -> LessonSessionSnapshot? { session }
    func loadPersistedLessonSession() async throws -> LessonSessionSnapshot? {
        if let loadHold { try await loadHold.wait() }
        if let loadError { throw loadError }
        return session
    }
    func saveLessonSession(_ session: LessonSessionSnapshot) async { self.session = session }
    func clearLessonSession() async { session = nil }
    func persistLessonSession(_ session: LessonSessionSnapshot) async throws {
        persistCalls += 1
        if let persistHold { try await persistHold.wait() }
        self.session = session
    }
    func discardPersistedLessonSession() async throws { discardCalls += 1; session = nil }
    func resetLessonSessionPersistence() async throws {
        if let resetHold { try await resetHold.wait() }
        session = nil
        loadError = nil
    }
    func completeLesson(assignmentID: Int, startedAt: Date) async throws {
        completed += 1
        if let completeHold { try await completeHold.wait() }
        if completeError { throw RetirementFailure.held }
    }
    func reconcileLessonCompletion(assignmentID: Int) async throws -> LessonCompletionReconciliation {
        if let reconcileHold { return try await reconcileHold.wait() }
        return .confirmedNotStarted
    }
}

@MainActor
private final class RetirementMaterialRepository: StudyMaterialRepositoryProtocol {
    var loadHold: LessonTestGate<Void>?
    var secondReadHold: LessonTestGate<Void>?
    var syncHold: LessonTestGate<Void>?
    var missingInitially = false
    var reads = 0
    var save: LessonTestGate<StudyMaterialSnapshot>?
    let snapshot = StudyMaterialSnapshot(subjectID: 101, meaningNote: "synthetic note", readingNote: nil,
                                         meaningSynonyms: [], updatedAt: Date(timeIntervalSince1970: 1))
    func syncStudyMaterials(subjectIDs: [Int]?) async throws {
        if let syncHold { try await syncHold.wait() }
    }
    func fetchStudyMaterial(subjectID: Int) async throws -> StudyMaterialSnapshot? {
        reads += 1
        if let loadHold { try await loadHold.wait() }
        if missingInitially, reads == 1 { return nil }
        if let secondReadHold { try await secondReadHold.wait() }
        return snapshot
    }
    func upsertStudyMaterial(subjectID: Int, meaningNote: String?, readingNote: String?, meaningSynonyms: [String]) async throws -> StudyMaterialSnapshot {
        if let save { return try await save.wait() }
        return snapshot
    }
}

@MainActor
private final class RetirementUsageRepository: UsagePatternRepositoryProtocol {
    var hold: LessonTestGate<Void>?
    func fetchUsagePatterns(for subject: SubjectSnapshot) async throws -> [UsagePattern] {
        if let hold { try await hold.wait() }
        return []
    }
}
