import Combine
import XCTest
import WaniKaniCore
@testable import WaniKani

@MainActor
final class ReviewHistoryLessonReplayTests: XCTestCase {
    func test_seed_usesVisibleNewestFirstOrderAndNewestSnapshotPerSubject() throws {
        let old = subject(101, slug: "older")
        let newest = subject(101, slug: "newest")
        let other = subject(202, object: "kana_vocabulary")
        let records = [
            attempt(old, assignmentID: 9001, wasCorrect: false),
            attempt(other, assignmentID: 9002, wasCorrect: true),
            attempt(newest, assignmentID: 9001, wasCorrect: true, questionType: .reading)
        ]

        let request = try availableRequest(records)

        XCTAssertEqual(request.orderedSubjectIDs, [101, 202])
        XCTAssertEqual(request.subjects, [newest, other])
        XCTAssertEqual(request.orderedSubjects, [newest, other])
        XCTAssertNil(request.restoredSubjectID)
    }

    func test_seed_includesCorrectWrongAndRetryAttemptsOnceBySubjectRatherThanAssignment() throws {
        let first = subject(101)
        let second = subject(202)
        let request = try availableRequest([
            attempt(first, assignmentID: 999, wasCorrect: false),
            attempt(first, assignmentID: 999, wasCorrect: false),
            attempt(second, assignmentID: 101, wasCorrect: true)
        ])

        XCTAssertEqual(request.orderedSubjectIDs, [202, 101])
    }

    func test_seed_hidesEmptyCooldownAndClosedGeneration_butAllowsCompletedHistory() throws {
        let records = [attempt(subject(101))]
        XCTAssertEqual(decision([]), .hidden)
        XCTAssertEqual(decision(records, allowed: false), .hidden)
        XCTAssertEqual(decision(records, open: false), .hidden)
        XCTAssertEqual(decision(records, allowed: false, complete: true, open: false), .hidden)
        guard case .available(let request) = decision(records, allowed: false, complete: true) else {
            return XCTFail("Completed History should still offer read-only replay")
        }
        XCTAssertEqual(request.orderedSubjectIDs, [101])
    }

    func test_seed_acceptsAllKnownTypesAndExplainsUnknownTypesWithoutPartialReplay() throws {
        let known = ["radical", "kanji", "vocabulary", "kana_vocabulary"]
            .enumerated().map { attempt(subject($0.offset + 1, object: $0.element)) }
        XCTAssertEqual(try availableRequest(known).orderedSubjectIDs, [4, 3, 2, 1])
        XCTAssertEqual(decision(known + [attempt(subject(5, object: "future_subject"))]), .unavailable)
        XCTAssertEqual(decision([
            attempt(subject(101, object: "future_subject")),
            attempt(subject(101, object: "kanji"))
        ]), .available(LessonContentReplayRequest(
            orderedSubjectIDs: [101], subjects: [subject(101, object: "kanji")]
        )))
    }

    func test_activation_closedGenerationCallsNoRestoreOrFactory() {
        let spy = RoutingSpy()
        spy.isOpen = false

        XCTAssertNil(spy.routing.activate(request: request()))
        XCTAssertEqual(spy.restoreCalls, [])
        XCTAssertEqual(spy.factoryRequests, [])
    }

    func test_activation_emptyRequestDoesNotTouchBookmarkOrFactory() {
        let spy = RoutingSpy()
        XCTAssertNil(spy.routing.activate(request: .init(orderedSubjectIDs: [], subjects: [])))
        XCTAssertEqual(spy.restoreCalls, [])
        XCTAssertEqual(spy.factoryRequests, [])
    }

    func test_activation_unknownTypeDoesNotTouchBookmarkOrFactory() {
        let spy = RoutingSpy()
        XCTAssertNil(spy.routing.activate(request: .init(
            orderedSubjectIDs: [101], subjects: [subject(101, object: "future_subject")]
        )))
        XCTAssertEqual(spy.restoreCalls, [])
        XCTAssertEqual(spy.factoryRequests, [])
    }

    func test_activation_normalizesExactListAndPassesItsRestoredSubjectToFactory() throws {
        let spy = RoutingSpy()
        spy.restoredID = 202
        let presentation = try XCTUnwrap(spy.routing.activate(request: .init(
            orderedSubjectIDs: [202, 101, 202, 404],
            subjects: [subject(101), subject(202)]
        )))

        XCTAssertEqual(spy.restoreCalls, [[202, 101]])
        XCTAssertEqual(spy.factoryRequests.map(\.orderedSubjectIDs), [[202, 101]])
        XCTAssertEqual(spy.factoryRequests.first?.restoredSubjectID, 202)
        XCTAssertEqual(presentation.generation, spy.generation)
        presentation.savePosition(101)
        presentation.savePosition(nil)
        XCTAssertEqual(spy.savedIDs, [101, nil])
        XCTAssertEqual(spy.savedQueues, [[202, 101], [202, 101]])
    }

    func test_activation_generationClosingDuringRestorePreventsFactory() {
        let spy = RoutingSpy()
        spy.closeDuringRestore = true
        XCTAssertNil(spy.routing.activate(request: request()))
        XCTAssertEqual(spy.restoreCalls, [[101]])
        XCTAssertEqual(spy.factoryRequests, [])
    }

    func test_activation_generationClosingDuringFactoryRetiresModelWithoutPublishingPresentation() throws {
        let spy = RoutingSpy()
        spy.closeDuringFactory = true
        XCTAssertNil(spy.routing.activate(request: request()))
        XCTAssertTrue(try XCTUnwrap(spy.createdModel).isRetired)
    }

    func test_activation_alreadyClosedObservationRetiresAndRefusesPublicationImmediately() throws {
        let spy = RoutingSpy()
        spy.closeDuringObservation = true
        var detachments = 0
        XCTAssertNil(spy.routing.activate(
            request: request(), onGenerationClosed: { detachments += 1 }
        ))
        XCTAssertTrue(try XCTUnwrap(spy.createdModel).isRetired)
        XCTAssertEqual(detachments, 1)
    }

    func test_presentation_closureObservationDoesNotRetainDiscardedPresenter() throws {
        let spy = RoutingSpy()
        var detachments = 0
        var presentation: ReviewHistoryLessonReplayPresentation? = try XCTUnwrap(spy.routing.activate(
            request: request(), onGenerationClosed: { detachments += 1 }
        ))
        weak var weakPresentation = presentation
        presentation = nil
        XCTAssertNil(weakPresentation)
        spy.isOpen = false
        XCTAssertEqual(detachments, 0)
    }

    func test_oldCallbacks_afterClosureWithSameGenerationCannotSaveClearOrCreateDetail() async throws {
        let spy = RoutingSpy()
        let presentation = try XCTUnwrap(spy.routing.activate(request: request()))
        // Closing acquisition does not require the coordinator to replace its
        // generation yet. This reproduces the old-active-scope draining window.
        spy.isOpen = false
        XCTAssertEqual(presentation.generation, spy.generation)

        presentation.savePosition(101)
        presentation.savePosition(nil)
        let unavailable = presentation.makeSubjectDetailViewModel(202)
        await unavailable.load()

        XCTAssertFalse(presentation.isActive)
        XCTAssertEqual(spy.savedIDs, [])
        XCTAssertEqual(spy.detailIDs, [])
        XCTAssertEqual(unavailable.state, .unavailable)
        XCTAssertNil(spy.routing.activate(request: request()))
    }

    func test_retirement_deniesLateCallbacksEvenWhileCapturedGenerationRemainsOpen() async throws {
        let spy = RoutingSpy()
        let presentation = try XCTUnwrap(spy.routing.activate(request: request()))
        presentation.retire()
        presentation.retire()

        presentation.savePosition(101)
        presentation.savePosition(nil)
        _ = presentation.makeSubjectDetailViewModel(202)
        await presentation.viewModel.load()

        XCTAssertTrue(presentation.isRetired)
        XCTAssertTrue(presentation.viewModel.isRetired)
        XCTAssertEqual(spy.savedIDs, [])
        XCTAssertEqual(spy.detailIDs, [])
        XCTAssertEqual(spy.repository.fetchLessonQueueCallCount, 0)
        XCTAssertEqual(spy.studyMaterials.fetchedSubjectIDs, [])
    }

    func test_activeDetailFactoryAndBookmarkWorkUntilPresentationIsDiscarded() throws {
        let spy = RoutingSpy()
        let presentation = try XCTUnwrap(spy.routing.activate(request: request()))
        _ = presentation.makeSubjectDetailViewModel(202)
        presentation.savePosition(101)

        XCTAssertEqual(spy.detailIDs, [202])
        XCTAssertEqual(spy.savedIDs, [101])
        XCTAssertFalse(presentation.viewModel.isRetired)
        presentation.retire()
        _ = presentation.makeSubjectDetailViewModel(303)
        XCTAssertEqual(spy.detailIDs, [202])
    }

    func test_retirement_whileContentIsHeldRejectsLateMaterialAndOldPositionCallbacks() async throws {
        let spy = RoutingSpy()
        let heldMaterial = HeldHistoryReplayStudyMaterialRepository()
        let lifecycle = ReviewSessionEffectLifecycle(generation: spy.generation)
        let route = ReviewHistoryLessonReplayRouting(
            generation: spy.generation,
            isGenerationOpen: { lifecycle.isAcceptingEffects },
            makeViewModel: { request in
                LessonSessionViewModel(
                    repository: spy.repository,
                    studyMaterialRepository: heldMaterial,
                    contentReplayRequest: request
                )
            },
            restoredSubjectID: { _ in nil },
            savePosition: { id, ids in
                spy.savedIDs.append(id)
                spy.savedQueues.append(ids)
            },
            makeSubjectDetailViewModel: { id in spy.routing.makeSubjectDetailViewModel(id) },
            observeGenerationClosure: lifecycle.observeClosure
        )
        var dismissalCount = 0
        let presentation = try XCTUnwrap(route.activate(
            request: request(),
            onGenerationClosed: { dismissalCount += 1 }
        ))
        let load = Task { await presentation.viewModel.load() }
        await heldMaterial.waitForFetch()
        let drained = await lifecycle.closeAcquisitionAndDrain {
            // Retirement and detachment precede even task cancellation, without
            // waiting for SwiftUI or releasing the held content response.
            XCTAssertTrue(presentation.viewModel.isRetired)
            XCTAssertEqual(dismissalCount, 1)
        }
        XCTAssertTrue(drained.isDrained)
        await heldMaterial.releaseFetch()
        await load.value
        presentation.savePosition(101)
        presentation.savePosition(nil)
        _ = presentation.makeSubjectDetailViewModel(202)

        XCTAssertTrue(presentation.viewModel.isRetired)
        XCTAssertEqual(presentation.viewModel.state, .idle)
        XCTAssertNil(presentation.viewModel.studyMaterial)
        XCTAssertEqual(spy.savedIDs, [])
        XCTAssertEqual(spy.detailIDs, [])
        XCTAssertTrue(spy.repository.attemptedLessonAssignmentIDs.isEmpty)
    }

    private func decision(
        _ records: [ReviewSessionViewModel.ReviewAttemptRecord],
        allowed: Bool = true,
        complete: Bool = false,
        open: Bool = true
    ) -> ReviewHistoryLessonReplayPolicy.Decision {
        ReviewHistoryLessonReplayPolicy.decision(
            records: records,
            presentationEffectsAllowed: allowed,
            isComplete: complete,
            isGenerationOpen: open
        )
    }

    private func availableRequest(
        _ records: [ReviewSessionViewModel.ReviewAttemptRecord]
    ) throws -> LessonContentReplayRequest {
        guard case .available(let request) = decision(records) else {
            throw NSError(domain: "ReviewHistoryLessonReplayTests", code: 1)
        }
        return request
    }

    private func request() -> LessonContentReplayRequest {
        .init(orderedSubjectIDs: [101], subjects: [subject(101)])
    }

    private func subject(_ id: Int, object: String = "kanji", slug: String = "subject") -> SubjectSnapshot {
        SubjectSnapshot(
            id: id, object: object, characters: "字", slug: slug, level: 1,
            meanings: [], readings: []
        )
    }

    private func attempt(
        _ subject: SubjectSnapshot,
        assignmentID: Int = 9001,
        wasCorrect: Bool = true,
        questionType: ReviewSessionViewModel.QuestionType = .meaning
    ) -> ReviewSessionViewModel.ReviewAttemptRecord {
        .init(
            assignmentID: assignmentID, subject: subject, characters: subject.characters ?? "",
            subjectMeaning: subject.slug, questionType: questionType, userAnswer: "answer",
            wasCorrect: wasCorrect, timestamp: Date(timeIntervalSince1970: 1),
            startingSRSStage: nil, endingSRSStage: nil
        )
    }
}

@MainActor
private final class RoutingSpy {
    let generation = ReviewSessionEffectGeneration(rawValue: 42)
    private let closureNotifications = PassthroughSubject<Void, Never>()
    var isOpen = true {
        didSet {
            if oldValue && !isOpen { closureNotifications.send() }
        }
    }
    var closeDuringRestore = false
    var closeDuringFactory = false
    var closeDuringObservation = false
    var restoredID: Int?
    var restoreCalls: [[Int]] = []
    var factoryRequests: [LessonContentReplayRequest] = []
    var savedIDs: [Int?] = []
    var savedQueues: [[Int]] = []
    var detailIDs: [Int] = []
    var createdModel: LessonSessionViewModel?
    let repository = MockLessonSessionRepository()
    let studyMaterials = MockStudyMaterialRepository()

    func observeClosure(_ onClosed: @escaping @MainActor () -> Void) -> AnyCancellable {
        if closeDuringObservation { isOpen = false }
        guard isOpen else {
            onClosed()
            return AnyCancellable {}
        }
        return closureNotifications.sink { onClosed() }
    }

    var routing: ReviewHistoryLessonReplayRouting {
        .init(
            generation: generation,
            isGenerationOpen: { [self] in isOpen },
            makeViewModel: { [self] request in
                factoryRequests.append(request)
                let model = LessonSessionViewModel(
                    repository: repository,
                    studyMaterialRepository: studyMaterials,
                    contentReplayRequest: request
                )
                createdModel = model
                if closeDuringFactory { isOpen = false }
                return model
            },
            restoredSubjectID: { [self] ids in
                restoreCalls.append(ids)
                if closeDuringRestore { isOpen = false }
                return restoredID
            },
            savePosition: { [self] id, ids in
                savedIDs.append(id)
                savedQueues.append(ids)
            },
            makeSubjectDetailViewModel: { [self] id in
                detailIDs.append(id)
                return SubjectDetailViewModel(
                    subjectID: id,
                    repository: MockSubjectDetailRepository(),
                    relationsRepository: MockSubjectRelationsRepository(),
                    studyMaterialRepository: studyMaterials,
                    usagePatternRepository: EmptyUsagePatternRepository(),
                    progressRepository: HistoryReplayTestProgressRepository()
                )
            },
            observeGenerationClosure: observeClosure
        )
    }
}

private struct HistoryReplayTestProgressRepository: SubjectProgressRepositoryProtocol {
    func fetchAssignment(subjectID: Int) async throws -> AssignmentSnapshot? { nil }
}

private actor HeldHistoryReplayStudyMaterialRepository: StudyMaterialRepositoryProtocol {
    private var hasStarted = false
    private var startWaiter: CheckedContinuation<Void, Never>?
    private var fetchWaiter: CheckedContinuation<StudyMaterialSnapshot?, Never>?

    func waitForFetch() async {
        guard !hasStarted else { return }
        await withCheckedContinuation { startWaiter = $0 }
    }

    func fetchStudyMaterial(subjectID: Int) async throws -> StudyMaterialSnapshot? {
        hasStarted = true
        startWaiter?.resume()
        startWaiter = nil
        return await withCheckedContinuation { fetchWaiter = $0 }
    }

    func releaseFetch() {
        fetchWaiter?.resume(returning: StudyMaterialSnapshot(
            subjectID: 101, meaningNote: "Late content", readingNote: nil,
            meaningSynonyms: [], updatedAt: Date(timeIntervalSince1970: 1)
        ))
        fetchWaiter = nil
    }

    func syncStudyMaterials(subjectIDs: [Int]?) async throws {}
    func upsertStudyMaterial(
        subjectID: Int, meaningNote: String?, readingNote: String?, meaningSynonyms: [String]
    ) async throws -> StudyMaterialSnapshot {
        throw CancellationError()
    }
}
