import Foundation
import Testing
import WaniKaniCore
@testable import WaniKani

@MainActor
struct LessonMaterialRouteEntryTests {
    @Test(.timeLimit(.minutes(1)), arguments: [false, true])
    func heldRefreshCannotGradeOldSynonymsOrPublishAfterOwnerEnds(retire: Bool) async throws {
        let (lessons, repository, material) = try await makeQuiz()
        let session = repository.lessonSession
        await material.holdNextFetch()
        let refresh = Task { await lessons.loadWhenPresented() }
        await material.waitForHeldFetch()
        #expect(lessons.isMeaningAnswerSourcePending)
        #expect(lessons.canSubmitCurrentAnswer == false)
        await lessons.submitCurrentAnswer()
        #expect(lessons.feedback == .none)
        #expect(repository.lessonSession == session)

        if retire { lessons.retire() } else { refresh.cancel() }
        await material.releaseHeldFetch(with: snapshot(note: "Obsolete held result", synonyms: ["Obsolete"]))
        await refresh.value
        #expect(lessons.studyMaterial?.meaningNote != "Obsolete held result")
        #expect(repository.lessonSession == session)
        #expect(repository.completedLessonAssignmentIDs.isEmpty)
        if retire {
            #expect(lessons.state == .idle)
            #expect(lessons.studyMaterial == nil)
            #expect(lessons.studyMaterialError == nil)
        } else {
            let empty = snapshot(note: nil, synonyms: [])
            await material.replace(with: empty)
            await lessons.loadWhenPresented()
            #expect(lessons.studyMaterial == empty)
            #expect(lessons.state == .quizzing)
            #expect(lessons.userAnswer == "Floor")
            #expect(repository.lessonSession == session)
            #expect(lessons.canSubmitCurrentAnswer)
        }
    }

    @Test
    func failedRefreshCanRetryWithoutRestartingQuizOrReusingRemovedSynonym() async throws {
        let (lessons, repository, material) = try await makeQuiz()
        let session = repository.lessonSession
        await material.failNextFetch()
        await lessons.loadWhenPresented()
        try #require(lessons.studyMaterialError != nil)
        #expect(lessons.answerLookupErrorMessage != nil)
        #expect(lessons.userAnswer == "Floor")
        #expect(repository.lessonSession == session)
        #expect(lessons.feedback == .none)

        let empty = snapshot(note: nil, synonyms: [])
        await material.replace(with: empty)
        await lessons.loadWhenPresented()
        #expect(lessons.studyMaterial == empty)
        #expect(lessons.studyMaterialError == nil)
        #expect(lessons.state == .quizzing)
        #expect(lessons.currentSubject?.id == 100)
        #expect(lessons.userAnswer == "Floor")
        #expect(repository.lessonSession == session)
        await lessons.submitCurrentAnswer()
        guard case .incorrect = lessons.feedback else {
            Issue.record("A removed synonym must not grade as correct after authoritative refresh.")
            return
        }
        #expect(repository.completedLessonAssignmentIDs.isEmpty)
    }

    @Test(.timeLimit(.minutes(1)))
    func routeReturnDuringHeldAnswerRetryCannotGradeRemovedSynonym() async throws {
        let (lessons, repository, material) = try await makeQuiz()
        let session = repository.lessonSession
        await material.failNextFetch()
        await lessons.loadWhenPresented()
        try #require(lessons.answerLookupErrorMessage != nil)

        await material.holdNextFetch()
        let answerCheck = Task { await lessons.submitCurrentAnswer() }
        await material.waitForHeldFetch()
        #expect(lessons.isCheckingAnswer)
        let empty = snapshot(note: nil, synonyms: [])
        // Represents the shared store after Detail has accepted its clear operation.
        await material.replace(with: empty)
        await lessons.loadWhenPresented()
        #expect(lessons.studyMaterial == empty)
        #expect(lessons.state == .quizzing)
        #expect(lessons.currentSubject?.id == 100)
        #expect(lessons.userAnswer == "Floor")
        #expect(repository.lessonSession == session)
        #expect(lessons.feedback == .none)

        await material.releaseHeldFetch(with: snapshot(note: "Original note", synonyms: ["Floor"]))
        await answerCheck.value
        #expect(lessons.studyMaterial == empty)
        #expect(lessons.isCheckingAnswer == false)
        guard case .incorrect = lessons.feedback else {
            Issue.record("An answer retry spanning route return must grade against the accepted clear, not its obsolete read.")
            return
        }
        #expect(repository.completedLessonAssignmentIDs.isEmpty)
    }

    private func makeQuiz() async throws -> (
        LessonSessionViewModel, MockLessonSessionRepository, RouteEntryMaterialRepository
    ) {
        let repository = MockLessonSessionRepository()
        repository.mockQueue = [LessonQueueItemSnapshot(
            assignmentID: 42,
            subject: SubjectSnapshot(
                id: 100, object: "radical", characters: "一", slug: "ground", level: 1,
                meanings: [MeaningSnapshot(meaning: "Ground", primary: true, acceptedAnswer: true)],
                readings: []
            )
        )]
        let material = RouteEntryMaterialRepository(snapshot(note: "Original note", synonyms: ["Floor"]))
        let lessons = LessonSessionViewModel(repository: repository, studyMaterialRepository: material)
        await lessons.load()
        try #require(await lessons.startQuiz() == .beganQuiz)
        lessons.userAnswer = "Floor"
        await lessons.persistDraftAnswer()
        return (lessons, repository, material)
    }

    private func snapshot(note: String?, synonyms: [String]) -> StudyMaterialSnapshot {
        StudyMaterialSnapshot(subjectID: 100, meaningNote: note, readingNote: nil,
                              meaningSynonyms: synonyms, updatedAt: Date(timeIntervalSince1970: 1))
    }
}

private actor RouteEntryMaterialRepository: StudyMaterialRepositoryProtocol {
    private var material: StudyMaterialSnapshot
    private var shouldHold = false
    private var shouldFail = false
    private var held: CheckedContinuation<StudyMaterialSnapshot?, Never>?
    private var started: CheckedContinuation<Void, Never>?

    init(_ material: StudyMaterialSnapshot) { self.material = material }
    func replace(with material: StudyMaterialSnapshot) { self.material = material }
    func holdNextFetch() { shouldHold = true }
    func failNextFetch() { shouldFail = true }

    func waitForHeldFetch() async {
        if held != nil { return }
        await withCheckedContinuation { started = $0 }
    }

    func releaseHeldFetch(with material: StudyMaterialSnapshot) {
        held?.resume(returning: material)
        held = nil
    }

    func fetchStudyMaterial(subjectID: Int) async throws -> StudyMaterialSnapshot? {
        if shouldFail {
            shouldFail = false
            throw NetworkError.noConnection
        }
        if shouldHold {
            shouldHold = false
            // Deliberately complete after cancellation to exercise the ViewModel's owner guard.
            return await withCheckedContinuation { continuation in
                held = continuation
                started?.resume()
                started = nil
            }
        }
        return material
    }

    func syncStudyMaterials(subjectIDs: [Int]?) async throws {}

    func upsertStudyMaterial(
        subjectID: Int, meaningNote: String?, readingNote: String?, meaningSynonyms: [String]
    ) async throws -> StudyMaterialSnapshot {
        Issue.record("Route-entry refresh must never write study material.")
        throw NetworkError.noConnection
    }
}
