import XCTest
import WaniKaniCore
@testable import WaniKani

actor RetiredDefinitionHeldMutationStore: SubjectStudyMaterialMutationStoreProtocol {
    private let base: UserDefaultsSubjectStudyMaterialMutationStore
    private let heldPhase: SubjectStudyMaterialMutationTransaction.Phase
    private let started: XCTestExpectation
    private var waiter: CheckedContinuation<Void, Never>?
    private var released = false
    private(set) var savedPhases: [SubjectStudyMaterialMutationTransaction.Phase] = []

    init(
        base: UserDefaultsSubjectStudyMaterialMutationStore,
        heldPhase: SubjectStudyMaterialMutationTransaction.Phase,
        started: XCTestExpectation
    ) {
        self.base = base
        self.heldPhase = heldPhase
        self.started = started
    }

    func loadTransaction() async throws -> SubjectStudyMaterialMutationTransaction? {
        try await base.loadTransaction()
    }

    func saveTransaction(_ transaction: SubjectStudyMaterialMutationTransaction) async throws {
        savedPhases.append(transaction.phase)
        if transaction.phase == heldPhase, !released {
            await withCheckedContinuation { continuation in
                waiter = continuation
                started.fulfill()
            }
        }
        try await base.saveTransaction(transaction)
    }

    func clearTransaction(id: String) async throws { try await base.clearTransaction(id: id) }

    func release() {
        released = true
        waiter?.resume()
        waiter = nil
    }
}

actor RetiredDefinitionMutationWriter: SubjectStudyMaterialMutationWriterProtocol {
    let started: XCTestExpectation?
    private let failure: SubjectStudyMaterialMutationError?
    private var waiter: CheckedContinuation<Void, Never>?
    private var released = false
    private(set) var attempts: [SubjectStudyMaterialMutationAttempt] = []

    init(started: XCTestExpectation? = nil, failure: SubjectStudyMaterialMutationError? = nil) {
        self.started = started
        self.failure = failure
    }

    func submitStudyMaterialMutation(
        _ attempt: SubjectStudyMaterialMutationAttempt
    ) async throws -> SubjectStudyMaterialMutationResult {
        attempts.append(attempt)
        if let started, !released {
            await withCheckedContinuation { continuation in
                waiter = continuation
                started.fulfill()
            }
        }
        if let failure { throw failure }
        return SubjectStudyMaterialMutationResult(payload: attempt.payload, updatedAt: RetiredMutationClock.now)
    }

    func release() {
        released = true
        waiter?.resume()
        waiter = nil
    }
}

struct RetiredMutationClock: DashboardClock {
    static let now = Date(timeIntervalSince1970: 1_800_000_000)
    func currentDate() -> Date { Self.now }
}

actor RetiredDefinitionMutationReconciler: SubjectStudyMaterialMutationReconcilerProtocol {
    private let started: XCTestExpectation
    private let result: SubjectStudyMaterialMutationReconciliation
    private var waiter: CheckedContinuation<Void, Never>?

    init(started: XCTestExpectation, result: SubjectStudyMaterialMutationReconciliation) {
        self.started = started
        self.result = result
    }

    func reconcileStudyMaterialMutation(
        _ attempt: SubjectStudyMaterialMutationAttempt
    ) async throws -> SubjectStudyMaterialMutationReconciliation {
        await withCheckedContinuation { continuation in
            waiter = continuation
            started.fulfill()
        }
        return result
    }

    func release() {
        waiter?.resume()
        waiter = nil
    }
}

@MainActor
struct RetiredDefinitionMutationFixture {
    static let key = "account-A.subject-202"
    let defaults: UserDefaults
    let generation = SubjectStudyMaterialMutationGeneration()
    let repository: HistoryReplayHeldDefinitionRepository
    let coordinator = SubjectStudyMaterialSaveCoordinator()
    let lifecycle = ReviewSessionEffectLifecycle()
    let store: UserDefaultsSubjectStudyMaterialMutationStore

    init(defaults: UserDefaults) {
        self.defaults = defaults
        repository = HistoryReplayHeldDefinitionRepository(
            heldReads: [], started: XCTestExpectation(description: "No held repository reads")
        )
        store = UserDefaultsSubjectStudyMaterialMutationStore(
            defaults: defaults, key: Self.key, generation: generation
        )
    }

    func makeDetail(
        store: (any SubjectStudyMaterialMutationStoreProtocol)? = nil,
        writer: any SubjectStudyMaterialMutationWriterProtocol,
        reconciler: (any SubjectStudyMaterialMutationReconcilerProtocol)? = nil
    ) -> SubjectDetailViewModel {
        SubjectDetailViewModel(
            subjectID: 202, repository: repository, relationsRepository: repository,
            studyMaterialRepository: repository, usagePatternRepository: repository,
            progressRepository: repository, statisticsRepository: repository, clock: RetiredMutationClock(),
            studyMaterialMutationWriter: writer, studyMaterialMutationStore: store ?? self.store,
            studyMaterialMutationReconciler: reconciler ?? RepositorySubjectStudyMaterialMutationGateway(
                repository: repository
            ),
            studyMaterialSaveCoordinator: coordinator, studyMaterialMutationIDProvider: { "frozen-retired-edit" }
        )
    }

    func presentation(for detail: SubjectDetailViewModel) throws -> ReviewHistoryLessonReplayPresentation {
        let routing = ReviewHistoryLessonReplayRouting(
            generation: ReviewSessionEffectGeneration(rawValue: 0), isGenerationOpen: { true },
            makeViewModel: { request in
                LessonSessionViewModel(
                    repository: MockLessonSessionRepository(),
                    studyMaterialRepository: MockStudyMaterialRepository(), contentReplayRequest: request
                )
            },
            restoredSubjectID: { _ in nil }, savePosition: { _, _ in },
            makeSubjectDetailViewModel: { _ in detail },
            observeGenerationClosure: lifecycle.observeClosure
        )
        let presentation = try XCTUnwrap(routing.activate(
            request: .init(orderedSubjectIDs: [101], subjects: [HistoryReplayHeldDefinitionRepository.subject(101)]),
            onGenerationClosed: {}
        ))
        XCTAssertTrue(presentation.makeSubjectDetailViewModel(202) === detail)
        return presentation
    }

    func save(_ detail: SubjectDetailViewModel) async {
        await detail.saveStudyMaterial(
            meaningNote: "Frozen edited meaning", readingNote: "Frozen edited reading",
            meaningSynonyms: ["Frozen synonym"]
        )
    }

    var expectedAttempt: SubjectStudyMaterialMutationAttempt {
        SubjectStudyMaterialMutationAttempt(
            id: "frozen-retired-edit", payload: SubjectStudyMaterialMutationPayload(
                subjectID: 202, meaningNote: "Frozen edited meaning", readingNote: "Frozen edited reading",
                meaningSynonyms: ["Frozen synonym"]
            ), createdAt: RetiredMutationClock.now
        )
    }
}
