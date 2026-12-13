import Combine
import XCTest
import WaniKaniCore
@testable import WaniKani

@MainActor
final class LessonSessionViewModelTests: XCTestCase {
    private var repository: MockLessonSessionRepository!
    private var studyMaterialRepository: MockStudyMaterialRepository!
    private var sut: LessonSessionViewModel!

    override func setUp() {
        super.setUp()
        repository = MockLessonSessionRepository()
        studyMaterialRepository = MockStudyMaterialRepository()
        sut = LessonSessionViewModel(
            repository: repository,
            studyMaterialRepository: studyMaterialRepository
        )
    }

    override func tearDown() {
        sut = nil
        repository = nil
        studyMaterialRepository = nil
        super.tearDown()
    }

    func test_todayPrefetchStartsSavingOnlyWhenLessonsOpenAndRestoresThePosition() async {
        repository.mockQueue = [
            makeLessonQueueItem(assignmentID: 42, subjectID: 101, object: "radical", level: 1, meaning: "Sun"),
            makeLessonQueueItem(assignmentID: 43, subjectID: 102, object: "radical", level: 1, meaning: "Moon")
        ]
        await sut.prefetchIfNeeded()
        XCTAssertEqual(sut.state, .studying)
        XCTAssertEqual(sut.currentSubject?.id, 101)
        XCTAssertTrue(repository.lessonSession == nil, "Browsing Today must not create an unfinished lesson")

        await sut.loadWhenPresented()
        XCTAssertEqual(repository.lessonSession?.currentStudyAssignmentID, 42)
        await sut.showNextStudySubject()
        XCTAssertEqual(repository.lessonSession?.currentStudyAssignmentID, 43)

        let restored = LessonSessionViewModel(
            repository: repository, studyMaterialRepository: studyMaterialRepository
        )
        await restored.prefetchIfNeeded()
        XCTAssertEqual(restored.currentSubject?.id, 102)
        XCTAssertEqual(repository.lessonSession?.currentStudyAssignmentID, 43)
        XCTAssertTrue(repository.attemptedLessonAssignmentIDs.isEmpty)
    }

    func test_todayPrefetchOpeningLessonsDuringFetchSavesTheFirstPositionOnce() async {
        let item = makeLessonQueueItem(assignmentID: 42, subjectID: 101, object: "radical", level: 1, meaning: "Sun")
        let delayed = StaleLessonQueueRepository(firstQueue: [item], secondQueue: [])
        let model = LessonSessionViewModel(repository: delayed, studyMaterialRepository: studyMaterialRepository)
        let prefetch = Task { await model.prefetchIfNeeded() }
        await delayed.waitForFirstRequest()
        await model.loadWhenPresented()
        await delayed.resolveFirstRequest()
        await prefetch.value

        let writes = await delayed.savedPositions
        XCTAssertEqual(writes, [42])
        XCTAssertEqual(model.state, .studying)
    }

    func test_todayPrefetchFirstWriteFailureIsRecoverableWhenLessonsOpen() async {
        let item = makeLessonQueueItem(assignmentID: 42, subjectID: 101, object: "radical", level: 1, meaning: "Sun")
        let failing = FailsFirstLessonSessionWriteRepository(queue: [item])
        let model = LessonSessionViewModel(repository: failing, studyMaterialRepository: studyMaterialRepository)
        await model.prefetchIfNeeded()
        XCTAssertEqual(model.state, .studying)
        await model.loadWhenPresented()
        guard case .retryWrite = model.sessionPersistenceRecovery else {
            return XCTFail("The first write belongs to the lesson the learner opened")
        }
        await model.recoverSessionPersistence()
        let writes = await failing.attemptedSnapshots()
        XCTAssertEqual(writes.count, 2)
        XCTAssertEqual(writes.first, writes.last)
        XCTAssertEqual(writes.first?.currentStudyAssignmentID, 42)
        XCTAssertEqual(model.state, .studying)
    }

    func test_load_whenQueueEmpty_clearsStaleSessionAndRemainsEmptyAfterReconstruction() async {
        repository.mockQueue = []
        repository.lessonSession = LessonSessionSnapshot(
            remainingAssignmentIDs: [42],
            phase: .studying,
            questionType: .meaning,
            currentStudyAssignmentID: 42
        )

        await sut.load()

        XCTAssertEqual(sut.state, .empty)
        XCTAssertEqual(sut.progressText, "0/0")
        XCTAssertNil(repository.lessonSession)

        let reconstructed = LessonSessionViewModel(
            repository: repository,
            studyMaterialRepository: studyMaterialRepository
        )
        await reconstructed.load()

        XCTAssertEqual(reconstructed.state, .empty)
        XCTAssertEqual(reconstructed.progressText, "0/0")
        XCTAssertNil(repository.lessonSession)
        XCTAssertEqual(repository.fetchLessonQueueCallCount, 2)
    }

    func test_contentReplay_filtersDeduplicatesAndPreservesExplicitSubjectOrder_withoutLessonMutation() async {
        let first = makeLessonQueueItem(
            assignmentID: 501,
            subjectID: 101,
            object: "radical",
            level: 1,
            meaning: "Ground"
        )
        let second = makeLessonQueueItem(
            assignmentID: 502,
            subjectID: 202,
            object: "kanji",
            level: 2,
            meaning: "School"
        )
        let ordinarySession = LessonSessionSnapshot(
            remainingAssignmentIDs: [999],
            phase: .studying,
            questionType: .meaning,
            currentStudyAssignmentID: 999
        )
        repository.mockQueue = [first]
        repository.lessonSession = ordinarySession
        sut = LessonSessionViewModel(
            repository: repository,
            studyMaterialRepository: studyMaterialRepository,
            contentReplayRequest: LessonContentReplayRequest(
                orderedSubjectIDs: [202, 101, 202, 404],
                subjects: [first.subject, second.subject]
            )
        )

        await sut.load()

        XCTAssertEqual(sut.state, .studying)
        XCTAssertEqual(sut.currentSubject?.id, 202)
        XCTAssertEqual(sut.progressText, "1/2")
        XCTAssertEqual(sut.studyPrimaryAction, .nextSubject)
        XCTAssertFalse(sut.canOpenLessonPicker)
        XCTAssertEqual(repository.fetchLessonQueueCallCount, 0)
        XCTAssertEqual(repository.lessonSession, ordinarySession)
        await sut.saveStudyMaterial(
            meaningNote: "Must not save",
            readingNote: nil,
            meaningSynonyms: ["Blocked"]
        )
        XCTAssertTrue(studyMaterialRepository.upsertedSubjectIDs.isEmpty)

        await sut.showNextStudySubject()

        XCTAssertEqual(sut.currentSubject?.id, 101)
        XCTAssertEqual(sut.progressText, "2/2")
        XCTAssertEqual(sut.studyPrimaryAction, .finishReplay)
        let quizTransition = await sut.startQuiz()
        XCTAssertEqual(quizTransition, .unavailable)
        XCTAssertTrue(repository.attemptedLessonAssignmentIDs.isEmpty)
        XCTAssertTrue(repository.reconciledLessonAssignmentIDs.isEmpty)
        XCTAssertEqual(repository.lessonSession, ordinarySession)

        sut.finishContentReplay()

        XCTAssertEqual(sut.state, .complete)
        XCTAssertEqual(sut.progressText, "2/2")
        XCTAssertTrue(repository.completedLessonAssignmentIDs.isEmpty)
        XCTAssertEqual(repository.lessonSession, ordinarySession)
    }

    func test_contentReplay_allActionsLeaveOrdinaryRepositoryAndStudyMaterialMutationCountersAtZero() async {
        let first = makeLessonQueueItem(
            assignmentID: 601,
            subjectID: 211,
            object: "radical",
            level: 2,
            meaning: "Ground"
        )
        let second = makeLessonQueueItem(
            assignmentID: 602,
            subjectID: 212,
            object: "vocabulary",
            level: 2,
            meaning: "Room",
            readings: [ReadingSnapshot(reading: "へや", primary: true, acceptedAnswer: true)]
        )
        let replayRepository = ReplayIsolationLessonRepository()
        let replayStudyMaterialRepository = MockStudyMaterialRepository()
        let viewModel = LessonSessionViewModel(
            repository: replayRepository,
            studyMaterialRepository: replayStudyMaterialRepository,
            contentReplayRequest: LessonContentReplayRequest(
                orderedSubjectIDs: [211, 212],
                subjects: [first.subject, second.subject]
            )
        )

        await viewModel.load()
        await viewModel.loadLessonPicker()
        viewModel.toggleLessonSelection(601)
        viewModel.selectAllAvailableLessons()
        viewModel.selectAllLessons(
            in: LessonPickerGroup(level: 2, subjectType: "radical", items: [first])
        )
        await viewModel.startPickedLessons()
        await viewModel.showNextStudySubject()
        XCTAssertEqual(viewModel.currentSubject?.id, 212)
        await viewModel.showPreviousStudySubject()
        XCTAssertEqual(viewModel.currentSubject?.id, 211)
        await viewModel.showNextStudySubject()
        XCTAssertEqual(viewModel.currentSubject?.id, 212)
        _ = await viewModel.startQuiz()
        viewModel.userAnswer = "Room"
        await viewModel.submitCurrentAnswer()
        await viewModel.retryPendingCompletion()
        await viewModel.persistDraftAnswer()
        await viewModel.recoverSessionPersistence()
        await viewModel.continueAfterCorrectAnswer()
        await viewModel.continueAfterIncorrectAnswer()
        await viewModel.nextSubjectWithoutQuiz()
        XCTAssertEqual(viewModel.currentSubject?.id, 212)
        await viewModel.saveStudyMaterial(
            meaningNote: "Must not save",
            readingNote: "Must not save",
            meaningSynonyms: ["Blocked"]
        )
        viewModel.finishContentReplay()

        let observations = await replayRepository.observations()
        XCTAssertEqual(observations.lessonQueueFetches, 0)
        XCTAssertEqual(observations.availableQueueFetches, 0)
        XCTAssertEqual(observations.sessionReads, 0)
        XCTAssertEqual(observations.sessionWrites, 0)
        XCTAssertEqual(observations.sessionClears, 0)
        XCTAssertEqual(observations.sessionResets, 0)
        XCTAssertEqual(observations.assignmentCompletions, 0)
        XCTAssertEqual(observations.completionReconciliations, 0)
        XCTAssertTrue(replayStudyMaterialRepository.upsertedSubjectIDs.isEmpty)
    }

    func test_contentReplay_whenNoRequestedSubjectsAreAvailable_isEmptyWithoutClearingOrdinarySession() async {
        let ordinarySession = LessonSessionSnapshot(
            remainingAssignmentIDs: [700],
            phase: .studying,
            questionType: .meaning,
            currentStudyAssignmentID: 700
        )
        repository.lessonSession = ordinarySession
        sut = LessonSessionViewModel(
            repository: repository,
            studyMaterialRepository: studyMaterialRepository,
            contentReplayRequest: LessonContentReplayRequest(
                orderedSubjectIDs: [404],
                subjects: []
            )
        )

        await sut.load()

        XCTAssertEqual(sut.state, .empty)
        XCTAssertNil(sut.currentSubject)
        XCTAssertEqual(repository.fetchLessonQueueCallCount, 0)
        XCTAssertEqual(repository.lessonSession, ordinarySession)
        XCTAssertTrue(repository.attemptedLessonAssignmentIDs.isEmpty)
    }

    func test_contentReplay_reconstructionRestoresExactRequestedSubject_withoutOrdinaryPersistence() async {
        let first = makeLessonQueueItem(
            assignmentID: 801,
            subjectID: 301,
            object: "kanji",
            level: 3,
            meaning: "River"
        )
        let second = makeLessonQueueItem(
            assignmentID: 802,
            subjectID: 302,
            object: "vocabulary",
            level: 3,
            meaning: "Stream"
        )
        let ordinarySession = LessonSessionSnapshot(
            remainingAssignmentIDs: [900],
            phase: .studying,
            questionType: .meaning,
            currentStudyAssignmentID: 900
        )
        repository.lessonSession = ordinarySession
        sut = LessonSessionViewModel(
            repository: repository,
            studyMaterialRepository: studyMaterialRepository,
            contentReplayRequest: LessonContentReplayRequest(
                orderedSubjectIDs: [301, 302],
                subjects: [first.subject, second.subject],
                restoredSubjectID: 302
            )
        )

        await sut.load()

        XCTAssertEqual(sut.state, .studying)
        XCTAssertEqual(sut.currentSubject?.id, 302)
        XCTAssertEqual(sut.progressText, "2/2")
        XCTAssertTrue(sut.canStudyPreviousSubject)
        XCTAssertEqual(sut.studyPrimaryAction, .finishReplay)
        XCTAssertEqual(repository.fetchLessonQueueCallCount, 0)
        XCTAssertEqual(repository.lessonSession, ordinarySession)

        let invalidRestoration = LessonSessionViewModel(
            repository: repository,
            studyMaterialRepository: studyMaterialRepository,
            contentReplayRequest: LessonContentReplayRequest(
                orderedSubjectIDs: [301, 302],
                subjects: [first.subject, second.subject],
                restoredSubjectID: 999
            )
        )
        await invalidRestoration.load()

        XCTAssertEqual(invalidRestoration.currentSubject?.id, 301)
        XCTAssertEqual(invalidRestoration.progressText, "1/2")
        XCTAssertEqual(repository.fetchLessonQueueCallCount, 0)
        XCTAssertEqual(repository.lessonSession, ordinarySession)
    }

    func test_contentReplay_whileFinalSubjectContentIsHeld_rejectsFinishUntilContentSettles() async {
        let first = makeRelationshipQueueItem(
            assignmentID: 801,
            subjectID: 301,
            componentIDs: [],
            exampleIDs: []
        ).subject
        let final = makeRelationshipQueueItem(
            assignmentID: 802,
            subjectID: 302,
            componentIDs: [401],
            exampleIDs: []
        ).subject
        let controlledRepository = ControlledLessonRelationshipRepository(queue: [])
        sut = LessonSessionViewModel(
            repository: controlledRepository,
            studyMaterialRepository: studyMaterialRepository,
            contentReplayRequest: LessonContentReplayRequest(
                orderedSubjectIDs: [301, 302],
                subjects: [first, final],
                restoredSubjectID: 302
            )
        )

        let loadTask = Task { await sut.load() }
        await controlledRepository.waitForRequest(ids: [401])

        XCTAssertEqual(sut.state, .studying)
        XCTAssertEqual(sut.currentSubject?.id, 302)
        XCTAssertEqual(sut.progressText, "2/2")
        XCTAssertEqual(sut.studyPrimaryAction, .finishReplay)
        XCTAssertTrue(sut.isStudyNavigationInFlight)
        XCTAssertTrue(sut.isPreviousStudyNavigationLoading)
        XCTAssertEqual(
            sut.primaryStudyAccessibilityHint,
            "Wait for the current subject content to finish loading."
        )

        sut.finishContentReplay()

        XCTAssertEqual(sut.state, .studying)

        await controlledRepository.resolveRequest(
            ids: [401],
            subjects: [makeRelatedSubject(id: 401, object: "radical", characters: "一")]
        )
        await loadTask.value

        XCTAssertFalse(sut.isStudyNavigationInFlight)
        XCTAssertEqual(
            sut.primaryStudyAccessibilityHint,
            "Finishes this read-only lesson replay without changing your progress."
        )

        sut.finishContentReplay()

        XCTAssertEqual(sut.state, .complete)
    }

    func test_studyNavigationLoadingPresentation_whileOneSubjectReplayIsHeld_preservesOrdinaryPreviousState() async {
        let subject = makeRelationshipQueueItem(
            assignmentID: 801,
            subjectID: 301,
            componentIDs: [401],
            exampleIDs: []
        ).subject
        let controlledRepository = ControlledLessonRelationshipRepository(queue: [])
        sut = LessonSessionViewModel(
            repository: controlledRepository,
            studyMaterialRepository: studyMaterialRepository,
            contentReplayRequest: LessonContentReplayRequest(
                orderedSubjectIDs: [301],
                subjects: [subject],
                restoredSubjectID: 301
            )
        )

        let loadTask = Task { await sut.load() }
        await controlledRepository.waitForRequest(ids: [401])

        XCTAssertEqual(sut.state, .studying)
        XCTAssertEqual(sut.currentSubject?.id, 301)
        XCTAssertEqual(sut.progressText, "1/1")
        XCTAssertEqual(sut.studyPrimaryAction, .finishReplay)
        XCTAssertTrue(sut.isStudyNavigationInFlight)
        XCTAssertFalse(sut.canStudyPreviousSubject)
        XCTAssertFalse(sut.isPreviousStudyNavigationLoading)
        XCTAssertEqual(
            sut.previousStudyAccessibilityHint,
            "There is no previous subject available."
        )
        XCTAssertEqual(
            sut.primaryStudyAccessibilityHint,
            "Wait for the current subject content to finish loading."
        )

        await controlledRepository.resolveRequest(
            ids: [401],
            subjects: [makeRelatedSubject(id: 401, object: "radical", characters: "一")]
        )
        await loadTask.value

        XCTAssertFalse(sut.isStudyNavigationInFlight)
        XCTAssertFalse(sut.canStudyPreviousSubject)
        XCTAssertFalse(sut.isPreviousStudyNavigationLoading)
    }

    func test_relatedSubjectPresentation_whenCharactersAndArtworkExist_prefersCharacters() {
        let subject = SubjectSnapshot(
            id: 201,
            object: "radical",
            characters: "木",
            characterImages: [
                CharacterImage(url: "file:///tmp/tree.png", contentType: "image/png")
            ],
            slug: "tree",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "Tree", primary: true, acceptedAnswer: true)],
            readings: []
        )

        let presentation = LessonRelatedSubjectPresentation(subject: subject)

        XCTAssertEqual(presentation.identity, .characters("木"))
    }

    func test_relatedSubjectPresentation_whenCharactersMissing_usesPreferredArtwork() {
        let artworkURL = URL(fileURLWithPath: "/tmp/tree.png")
        let subject = SubjectSnapshot(
            id: 201,
            object: "radical",
            characters: nil,
            characterImages: [
                CharacterImage(url: artworkURL.absoluteString, contentType: "image/png")
            ],
            slug: "tree",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "Tree", primary: true, acceptedAnswer: true)],
            readings: []
        )

        let presentation = LessonRelatedSubjectPresentation(subject: subject)

        XCTAssertEqual(presentation.identity, .artwork(artworkURL))
    }

    func test_quizSubjectPresentation_withoutCharacters_neverFallsBackToAnswerText() {
        let artworkURL = URL(fileURLWithPath: "/tmp/tree.png")
        for images in [[], [CharacterImage(url: artworkURL.absoluteString, contentType: "image/png")]] {
            let subject = SubjectSnapshot(
                id: 201,
                object: "radical",
                characters: nil,
                characterImages: images,
                slug: "tree",
                level: 1,
                meanings: [MeaningSnapshot(meaning: "Tree", primary: true, acceptedAnswer: true)],
                readings: []
            )
            let presentation = LessonRelatedSubjectPresentation(subject: subject, context: .quiz)

            XCTAssertEqual(presentation.headerTitle, "Lesson Quiz")
            XCTAssertEqual(
                presentation.identity,
                images.isEmpty ? .slug("Character unavailable") : .artwork(artworkURL)
            )
            XCTAssertFalse(presentation.accessibilityLabel.lowercased().contains("tree"))
            XCTAssertEqual(LessonRelatedSubjectPresentation(subject: subject).meaning, "Tree")
        }
    }

    func test_relatedContentOwnerFamily_mapsEveryAuditedSubjectFamily() {
        XCTAssertEqual(
            LessonRelatedContentOwnerFamily(subjectObject: "radical", family: .examples),
            .radicalExamples
        )
        XCTAssertEqual(
            LessonRelatedContentOwnerFamily(subjectObject: "kanji", family: .components),
            .kanjiComponents
        )
        XCTAssertEqual(
            LessonRelatedContentOwnerFamily(subjectObject: "kanji", family: .examples),
            .kanjiExamples
        )
        XCTAssertEqual(
            LessonRelatedContentOwnerFamily(subjectObject: "vocabulary", family: .components),
            .vocabularyComponents
        )
        XCTAssertNil(LessonRelatedContentOwnerFamily(subjectObject: "radical", family: .components))
    }

    func test_studyNavigation_movesAcrossBatchBeforeQuiz() async {
        repository.mockQueue = [
            LessonQueueItemSnapshot(
                assignmentID: 40,
                subject: SubjectSnapshot(
                    id: 98,
                    object: "radical",
                    characters: "一",
                    slug: "ground",
                    level: 1,
                    meanings: [MeaningSnapshot(meaning: "Ground", primary: true, acceptedAnswer: true)],
                    readings: []
                )
            ),
            LessonQueueItemSnapshot(
                assignmentID: 41,
                subject: SubjectSnapshot(
                    id: 99,
                    object: "radical",
                    characters: "二",
                    slug: "two",
                    level: 1,
                    meanings: [MeaningSnapshot(meaning: "Two", primary: true, acceptedAnswer: true)],
                    readings: []
                )
            )
        ]

        await sut.load()

        XCTAssertEqual(sut.state, .studying)
        XCTAssertEqual(sut.currentSubject?.id, 98)
        XCTAssertEqual(sut.progressText, "1/2")
        XCTAssertFalse(sut.canStudyPreviousSubject)
        XCTAssertTrue(sut.canStudyNextSubject)
        XCTAssertEqual(sut.studyPrimaryAction, .nextSubject)

        await sut.showNextStudySubject()

        XCTAssertEqual(sut.currentSubject?.id, 99)
        XCTAssertEqual(sut.progressText, "2/2")
        XCTAssertTrue(sut.canStudyPreviousSubject)
        XCTAssertFalse(sut.canStudyNextSubject)
        XCTAssertEqual(sut.studyPrimaryAction, .startQuiz)

        await sut.showPreviousStudySubject()

        XCTAssertEqual(sut.currentSubject?.id, 98)
        XCTAssertEqual(sut.progressText, "1/2")
        XCTAssertEqual(sut.studyPrimaryAction, .nextSubject)
    }

    func test_studyNavigation_whileContentLoadIsSuspended_preventsSkipAndEarlyQuizTransition() async {
        let controlledRepository = ControlledLessonRelationshipRepository(
            queue: [
                makeRelationshipQueueItem(
                    assignmentID: 40,
                    subjectID: 100,
                    componentIDs: [201],
                    exampleIDs: []
                ),
                makeRelationshipQueueItem(
                    assignmentID: 41,
                    subjectID: 101,
                    componentIDs: [202],
                    exampleIDs: []
                ),
                makeRelationshipQueueItem(
                    assignmentID: 42,
                    subjectID: 102,
                    componentIDs: [203],
                    exampleIDs: []
                )
            ]
        )
        sut = LessonSessionViewModel(
            repository: controlledRepository,
            studyMaterialRepository: studyMaterialRepository
        )

        let loadTask = Task { await sut.load() }
        await controlledRepository.waitForRequest(ids: [201])
        await controlledRepository.resolveRequest(
            ids: [201],
            subjects: [makeRelatedSubject(id: 201, object: "radical", characters: "一")]
        )
        await loadTask.value

        let secondSubjectTask = Task { await sut.showNextStudySubject() }
        await controlledRepository.waitForRequest(ids: [202])

        XCTAssertEqual(sut.currentSubject?.id, 101)
        XCTAssertTrue(sut.isStudyNavigationInFlight)
        XCTAssertFalse(sut.canStudyPreviousSubject)
        XCTAssertFalse(sut.canStudyNextSubject)
        XCTAssertTrue(sut.isPreviousStudyNavigationLoading)
        XCTAssertEqual(
            sut.previousStudyAccessibilityHint,
            "Wait for the current subject content to finish loading."
        )
        XCTAssertEqual(
            sut.primaryStudyAccessibilityHint,
            "Wait for the current subject content to finish loading."
        )

        await sut.showNextStudySubject()

        XCTAssertEqual(sut.currentSubject?.id, 101)

        await controlledRepository.resolveRequest(
            ids: [202],
            subjects: [makeRelatedSubject(id: 202, object: "radical", characters: "二")]
        )
        await secondSubjectTask.value

        let finalSubjectTask = Task { await sut.showNextStudySubject() }
        await controlledRepository.waitForRequest(ids: [203])

        XCTAssertEqual(sut.currentSubject?.id, 102)
        XCTAssertEqual(sut.studyPrimaryAction, .startQuiz)
        XCTAssertTrue(sut.isStudyNavigationInFlight)

        let earlyTransition = await sut.startQuiz()

        XCTAssertEqual(earlyTransition, .unavailable)
        XCTAssertEqual(sut.state, .studying)

        await controlledRepository.resolveRequest(
            ids: [203],
            subjects: [makeRelatedSubject(id: 203, object: "radical", characters: "三")]
        )
        await finalSubjectTask.value

        XCTAssertFalse(sut.isStudyNavigationInFlight)
        let settledTransition = await sut.startQuiz()
        XCTAssertEqual(settledTransition, .beganQuiz)
        XCTAssertEqual(sut.state, .quizzing)
        let attemptedAssignments = await controlledRepository.attemptedLessonAssignmentIDs()
        XCTAssertTrue(attemptedAssignments.isEmpty)
    }

    func test_load_whileRestoredStudyContentIsSuspended_preventsSkippingRestoredMiddleSubject() async {
        let controlledRepository = ControlledLessonRelationshipRepository(
            queue: [
                makeRelationshipQueueItem(
                    assignmentID: 40,
                    subjectID: 100,
                    componentIDs: [201],
                    exampleIDs: []
                ),
                makeRelationshipQueueItem(
                    assignmentID: 41,
                    subjectID: 101,
                    componentIDs: [202],
                    exampleIDs: []
                ),
                makeRelationshipQueueItem(
                    assignmentID: 42,
                    subjectID: 102,
                    componentIDs: [203],
                    exampleIDs: []
                )
            ],
            session: LessonSessionSnapshot(
                remainingAssignmentIDs: [40, 41, 42],
                totalAssignmentCount: 3,
                phase: .studying,
                questionType: .meaning,
                currentStudyAssignmentID: 41
            )
        )
        sut = LessonSessionViewModel(
            repository: controlledRepository,
            studyMaterialRepository: studyMaterialRepository
        )

        let loadTask = Task { await sut.load() }
        await controlledRepository.waitForRequest(ids: [202])

        XCTAssertEqual(sut.state, .studying)
        XCTAssertEqual(sut.currentSubject?.id, 101)
        XCTAssertEqual(sut.progressText, "2/3")
        XCTAssertTrue(sut.isStudyNavigationInFlight)
        XCTAssertFalse(sut.canStudyPreviousSubject)
        XCTAssertFalse(sut.canStudyNextSubject)
        XCTAssertTrue(sut.isPreviousStudyNavigationLoading)
        XCTAssertEqual(
            sut.previousStudyAccessibilityHint,
            "Wait for the current subject content to finish loading."
        )
        XCTAssertEqual(
            sut.primaryStudyAccessibilityHint,
            "Wait for the current subject content to finish loading."
        )

        await sut.showNextStudySubject()

        XCTAssertEqual(sut.currentSubject?.id, 101)

        await controlledRepository.resolveRequest(
            ids: [202],
            subjects: [makeRelatedSubject(id: 202, object: "radical", characters: "\u{4e8c}")]
        )
        await loadTask.value

        XCTAssertFalse(sut.isStudyNavigationInFlight)
        XCTAssertTrue(sut.canStudyPreviousSubject)
        XCTAssertTrue(sut.canStudyNextSubject)
        XCTAssertEqual(
            sut.previousStudyAccessibilityHint,
            "Shows the previous subject in this lesson batch."
        )
        XCTAssertEqual(
            sut.primaryStudyAccessibilityHint,
            "Shows the next subject in this lesson batch."
        )
        XCTAssertEqual(sut.currentSubject?.id, 101)
        XCTAssertEqual(sut.progressText, "2/3")
    }

    func test_startPickedLessons_whenInterleavingMultipleLevels_roundRobinsTypesWithinEachLevel() async {
        repository.mockQueue = [
            makeLessonQueueItem(assignmentID: 40, subjectID: 98, object: "radical", level: 1, meaning: "Ground")
        ]
        repository.availableQueue = [
            makeLessonQueueItem(assignmentID: 40, subjectID: 98, object: "radical", level: 1, meaning: "Ground"),
            makeLessonQueueItem(assignmentID: 41, subjectID: 99, object: "radical", level: 1, meaning: "Line"),
            makeLessonQueueItem(assignmentID: 42, subjectID: 100, object: "kanji", level: 1, meaning: "School"),
            makeLessonQueueItem(assignmentID: 43, subjectID: 101, object: "vocabulary", level: 2, meaning: "School")
        ]

        await sut.load()
        await sut.loadLessonPicker()

        XCTAssertEqual(sut.lessonPickerGroups.map(\.title), ["Level 1 Radicals", "Level 1 Kanji", "Level 2 Vocabulary"])

        sut.selectAllAvailableLessons()
        sut.interleaveLessons = true
        await sut.startPickedLessons()

        XCTAssertEqual(sut.currentSubject?.id, 98)
        await sut.showNextStudySubject()
        XCTAssertEqual(sut.currentSubject?.id, 100)
        await sut.showNextStudySubject()
        XCTAssertEqual(sut.currentSubject?.id, 99)
        await sut.showNextStudySubject()
        XCTAssertEqual(sut.currentSubject?.id, 101)
    }

    func test_loadLessonPicker_whenReloadIsHeld_rejectsStaleStartAndPreservesSessionAfterEmptyResult() async {
        let queue = [
            makeLessonQueueItem(assignmentID: 42, subjectID: 100, object: "radical", level: 1, meaning: "Ground"),
            makeLessonQueueItem(assignmentID: 43, subjectID: 101, object: "kanji", level: 1, meaning: "School")
        ]
        let controlled = ControlledLessonPickerRepository(queue: queue)
        let viewModel = LessonSessionViewModel(repository: controlled, studyMaterialRepository: studyMaterialRepository)
        await viewModel.load()
        await viewModel.loadLessonPicker()
        viewModel.toggleLessonSelection(43)
        let savedSession = await controlled.session
        let savedCount = await controlled.saveCount

        let reload = Task { @MainActor in await viewModel.loadLessonPicker() }
        await controlled.waitForPickerRequest(2)
        XCTAssertTrue(viewModel.isLessonPickerLoading)
        XCTAssertFalse(viewModel.canStartPickedLessons)
        XCTAssertEqual(viewModel.lessonPickerFooterText, "Loading available lessons…")
        let staleStart = await viewModel.startPickedLessons()
        XCTAssertFalse(staleStart)
        XCTAssertEqual(viewModel.currentSubject?.id, 100)
        let sessionWhileHeld = await controlled.session
        let savesWhileHeld = await controlled.saveCount
        XCTAssertEqual(sessionWhileHeld, savedSession)
        XCTAssertEqual(savesWhileHeld, savedCount)

        await controlled.resolvePickerRequest(2, with: .success([]))
        await reload.value
        XCTAssertFalse(viewModel.isLessonPickerLoading)
        XCTAssertNil(viewModel.lessonPickerError)
        XCTAssertFalse(viewModel.hasAvailableLessons)
        XCTAssertFalse(viewModel.canStartPickedLessons)
        XCTAssertEqual(viewModel.lessonPickerFooterText, "No lessons are currently available")
        XCTAssertEqual(viewModel.selectedLessonCount, 0)
        let emptyStart = await viewModel.startPickedLessons()
        XCTAssertFalse(emptyStart)
        XCTAssertEqual(viewModel.currentSubject?.id, 100)
        let finalSession = await controlled.session
        let starts = await controlled.startedAssignmentIDs
        XCTAssertEqual(finalSession, savedSession)
        XCTAssertTrue(starts.isEmpty)
    }

    func test_loadLessonPicker_whenCancelled_thenReopenedErrorAndRetry_neverStartsUnreadyQueue() async {
        let queue = [
            makeLessonQueueItem(assignmentID: 42, subjectID: 100, object: "radical", level: 1, meaning: "Ground"),
            makeLessonQueueItem(assignmentID: 43, subjectID: 101, object: "kanji", level: 1, meaning: "School")
        ]
        let lateItem = makeLessonQueueItem(
            assignmentID: 44, subjectID: 102, object: "vocabulary", level: 1, meaning: "School"
        )
        let controlled = ControlledLessonPickerRepository(queue: queue)
        let viewModel = LessonSessionViewModel(repository: controlled, studyMaterialRepository: studyMaterialRepository)
        await viewModel.load()
        await viewModel.loadLessonPicker()
        let savedSession = await controlled.session

        let cancelled = Task { @MainActor in await viewModel.loadLessonPicker() }
        await controlled.waitForPickerRequest(2)
        cancelled.cancel()
        viewModel.cancelLessonPickerLoad()

        let reopened = Task { @MainActor in await viewModel.loadLessonPicker() }
        await controlled.waitForPickerRequest(3)
        await controlled.resolvePickerRequest(2, with: .success([lateItem]))
        await cancelled.value
        XCTAssertTrue(viewModel.isLessonPickerLoading, "A late dismissed read must not end the reopened read.")
        XCTAssertFalse(viewModel.lessonPickerGroups.flatMap(\.items).contains { $0.assignmentID == 44 })
        XCTAssertNil(viewModel.lessonPickerError)
        let heldStart = await viewModel.startPickedLessons()
        XCTAssertFalse(heldStart)
        await controlled.resolvePickerRequest(3, with: .failure(NetworkError.noConnection))
        await reopened.value
        XCTAssertNotNil(viewModel.lessonPickerError)
        XCTAssertFalse(viewModel.canStartPickedLessons)
        XCTAssertEqual(viewModel.lessonPickerFooterText, "Availability could not be loaded. Retry or cancel.")
        let failedStart = await viewModel.startPickedLessons()
        XCTAssertFalse(failedStart)
        let afterFailure = await controlled.session
        XCTAssertEqual(afterFailure, savedSession)
        XCTAssertEqual(viewModel.currentSubject?.id, 100)

        let retry = Task { @MainActor in await viewModel.loadLessonPicker() }
        await controlled.waitForPickerRequest(4)
        await controlled.resolvePickerRequest(4, with: .success([queue[1]]))
        await retry.value
        XCTAssertNil(viewModel.lessonPickerError)
        XCTAssertTrue(viewModel.canStartPickedLessons)
        let readyStart = await viewModel.startPickedLessons()
        XCTAssertTrue(readyStart)
        let selectedSession = await controlled.session
        let starts = await controlled.startedAssignmentIDs
        XCTAssertEqual(selectedSession?.remainingAssignmentIDs, [43])
        XCTAssertTrue(starts.isEmpty)
    }

    func test_loadLessonPicker_whenRepositoryOrderIsMixed_groupsLevelThenTypeInDisplayedOrder() async {
        repository.availableQueue = [
            makeLessonQueueItem(
                assignmentID: 43,
                subjectID: 103,
                object: "vocabulary",
                level: 2,
                meaning: "Zoo"
            ),
            makeLessonQueueItem(
                assignmentID: 42,
                subjectID: 102,
                object: "kanji",
                level: 1,
                meaning: "School"
            ),
            makeLessonQueueItem(
                assignmentID: 41,
                subjectID: 101,
                object: "radical",
                level: 2,
                meaning: "Zeta",
                lessonPosition: 1
            ),
            makeLessonQueueItem(
                assignmentID: 44,
                subjectID: 104,
                object: "radical",
                level: 2,
                meaning: "Alpha",
                lessonPosition: 2
            ),
            makeLessonQueueItem(
                assignmentID: 45,
                subjectID: 105,
                object: "kana_vocabulary",
                level: 2,
                meaning: "Usually"
            )
        ]

        await sut.loadLessonPicker()

        XCTAssertEqual(sut.lessonPickerLevelGroups.map(\.level), [1, 2])
        XCTAssertEqual(
            sut.lessonPickerLevelGroups.map { $0.subjectGroups.map(\.subjectType) },
            [["kanji"], ["radical", "vocabulary", "kana_vocabulary"]]
        )
        XCTAssertEqual(
            sut.lessonPickerLevelGroups.flatMap { levelGroup in
                levelGroup.subjectGroups.flatMap { $0.items.map(\.assignmentID) }
            },
            [42, 41, 44, 43, 45]
        )
        XCTAssertEqual(
            sut.lessonPickerLevelGroups[1].subjectGroups.last?.subjectTypeTitle,
            "Kana Vocabulary"
        )
    }

    func test_toggleAllLessons_whenUsingGlobalLevelOrTypeScope_updatesOnlyChosenScope() async throws {
        repository.availableQueue = [
            makeLessonQueueItem(
                assignmentID: 40,
                subjectID: 98,
                object: "radical",
                level: 1,
                meaning: "Ground"
            ),
            makeLessonQueueItem(
                assignmentID: 41,
                subjectID: 99,
                object: "kanji",
                level: 1,
                meaning: "School"
            ),
            makeLessonQueueItem(
                assignmentID: 42,
                subjectID: 100,
                object: "vocabulary",
                level: 2,
                meaning: "Room"
            )
        ]
        await sut.loadLessonPicker()
        let firstLevel = try XCTUnwrap(sut.lessonPickerLevelGroups.first)
        let radicalGroup = try XCTUnwrap(firstLevel.subjectGroups.first)

        sut.toggleAllAvailableLessons()

        XCTAssertEqual(sut.selectedLessonAssignmentIDs, [40, 41, 42])
        XCTAssertTrue(sut.areAllAvailableLessonsSelected)

        sut.toggleAllAvailableLessons()

        XCTAssertTrue(sut.selectedLessonAssignmentIDs.isEmpty)
        XCTAssertFalse(sut.areAllAvailableLessonsSelected)

        sut.toggleAllLessons(in: firstLevel)

        XCTAssertEqual(sut.selectedLessonAssignmentIDs, [40, 41])
        XCTAssertTrue(sut.areAllLessonsSelected(in: firstLevel))
        XCTAssertTrue(sut.areAllLessonsSelected(in: radicalGroup))

        sut.toggleAllLessons(in: radicalGroup)

        XCTAssertEqual(sut.selectedLessonAssignmentIDs, [41])
        XCTAssertFalse(sut.areAllLessonsSelected(in: firstLevel))
        XCTAssertFalse(sut.areAllLessonsSelected(in: radicalGroup))

        sut.toggleAllLessons(in: firstLevel)

        XCTAssertEqual(sut.selectedLessonAssignmentIDs, [40, 41])
    }

    func test_startPickedLessons_whenInterleaveIsOff_preservesAuthoritativeRepositoryOrder() async {
        repository.mockQueue = [
            makeLessonQueueItem(
                assignmentID: 43,
                subjectID: 103,
                object: "vocabulary",
                level: 2,
                meaning: "Zoo"
            )
        ]
        repository.availableQueue = [
            makeLessonQueueItem(
                assignmentID: 43,
                subjectID: 103,
                object: "vocabulary",
                level: 2,
                meaning: "Zoo"
            ),
            makeLessonQueueItem(
                assignmentID: 41,
                subjectID: 101,
                object: "radical",
                level: 1,
                meaning: "Zeta",
                lessonPosition: 1
            ),
            makeLessonQueueItem(
                assignmentID: 42,
                subjectID: 102,
                object: "kanji",
                level: 1,
                meaning: "School"
            ),
            makeLessonQueueItem(
                assignmentID: 44,
                subjectID: 104,
                object: "radical",
                level: 1,
                meaning: "Alpha",
                lessonPosition: 2
            )
        ]

        await sut.load()
        await sut.loadLessonPicker()
        sut.selectAllAvailableLessons()
        sut.interleaveLessons = false
        await sut.startPickedLessons()

        XCTAssertEqual(sut.currentSubject?.id, 103)
        await sut.showNextStudySubject()
        XCTAssertEqual(sut.currentSubject?.id, 101)
        await sut.showNextStudySubject()
        XCTAssertEqual(sut.currentSubject?.id, 102)
        await sut.showNextStudySubject()
        XCTAssertEqual(sut.currentSubject?.id, 104)
    }

    func test_startPickedLessons_whenSelectionIsEmpty_usesConfiguredBatchFromRepositoryOrder() async {
        repository.studySettings = StudySettingsSnapshot(
            autoplayAudio: false,
            lessonBatchSize: 3,
            maximumDailyLessons: 15,
            interleaveAdvancedLessons: false,
            reviewSRSUpdateIndicator: true,
            reviewPresentationOrder: .shuffled,
            undoButtonEnabled: true,
            lastSyncDate: nil
        )
        repository.mockQueue = [
            makeLessonQueueItem(
                assignmentID: 40,
                subjectID: 98,
                object: "radical",
                level: 1,
                meaning: "Ground"
            )
        ]
        repository.availableQueue = [
            makeLessonQueueItem(
                assignmentID: 43,
                subjectID: 103,
                object: "vocabulary",
                level: 2,
                meaning: "Zoo"
            ),
            makeLessonQueueItem(
                assignmentID: 41,
                subjectID: 101,
                object: "radical",
                level: 1,
                meaning: "Zeta",
                lessonPosition: 1
            ),
            makeLessonQueueItem(
                assignmentID: 42,
                subjectID: 102,
                object: "kanji",
                level: 1,
                meaning: "School"
            ),
            makeLessonQueueItem(
                assignmentID: 44,
                subjectID: 104,
                object: "radical",
                level: 1,
                meaning: "Alpha",
                lessonPosition: 2
            )
        ]

        await sut.load()
        await sut.loadLessonPicker()

        XCTAssertTrue(sut.selectedLessonAssignmentIDs.isEmpty)
        let didStart = await sut.startPickedLessons()
        XCTAssertTrue(didStart)
        XCTAssertEqual(sut.progressText, "1/3")
        XCTAssertEqual(sut.currentSubject?.id, 103)
        await sut.showNextStudySubject()
        XCTAssertEqual(sut.currentSubject?.id, 101)
        await sut.showNextStudySubject()
        XCTAssertEqual(sut.currentSubject?.id, 102)
        XCTAssertFalse(sut.canStudyNextSubject)
    }

    func test_load_whenDailyAllowanceIsZero_offersAdvancedSelectionAndPersistsItsQueue() async {
        repository.studySettings = StudySettingsSnapshot(
            autoplayAudio: false,
            lessonBatchSize: 3,
            maximumDailyLessons: 0,
            interleaveAdvancedLessons: false,
            undoButtonEnabled: true,
            lastSyncDate: nil
        )
        repository.mockQueue = []
        repository.availableQueue = [
            makeLessonQueueItem(assignmentID: 42, subjectID: 100, object: "radical", level: 1, meaning: "Ground"),
            makeLessonQueueItem(assignmentID: 43, subjectID: 101, object: "kanji", level: 1, meaning: "School")
        ]

        await sut.load()
        XCTAssertEqual(sut.state, .empty)
        XCTAssertTrue(sut.isDailyLessonAllowanceExhausted)
        XCTAssertTrue(sut.canOpenLessonPicker)
        XCTAssertNil(repository.lessonSession)
        await sut.loadLessonPicker()
        XCTAssertEqual(sut.availableLessonCount, 2)
        sut.toggleLessonSelection(43)
        let didStart = await sut.startPickedLessons()

        XCTAssertTrue(didStart)
        XCTAssertEqual(sut.state, .studying)
        XCTAssertEqual(sut.currentSubject?.id, 101)
        XCTAssertEqual(repository.lessonSession?.remainingAssignmentIDs, [43])
        XCTAssertEqual(repository.lessonSession?.currentStudyAssignmentID, 43)
        XCTAssertTrue(repository.attemptedLessonAssignmentIDs.isEmpty)
    }

    func test_startPickedLessons_whenNoLessonsAreAvailable_returnsFalseAndPreservesEmptyState() async {
        repository.mockQueue = []
        repository.availableQueue = []
        repository.studySettings = StudySettingsSnapshot(
            autoplayAudio: false, lessonBatchSize: 3, maximumDailyLessons: 0,
            undoButtonEnabled: true, lastSyncDate: nil
        )

        await sut.load()
        await sut.loadLessonPicker()

        XCTAssertEqual(sut.state, .empty)
        XCTAssertFalse(sut.isDailyLessonAllowanceExhausted)
        XCTAssertFalse(sut.canOpenLessonPicker)
        XCTAssertFalse(sut.hasAvailableLessons)
        XCTAssertTrue(sut.lessonPickerLevelGroups.isEmpty)
        let didStart = await sut.startPickedLessons()
        XCTAssertFalse(didStart)
        XCTAssertEqual(sut.state, .empty)
    }

    func test_loadWhenPresented_whenDailyLimitChanges_reloadsEmptyButPreservesActiveSession() async {
        repository.studySettings = StudySettingsSnapshot(
            autoplayAudio: false, lessonBatchSize: 3, maximumDailyLessons: 0,
            undoButtonEnabled: true, lastSyncDate: nil
        )
        repository.availableQueue = [
            makeLessonQueueItem(assignmentID: 42, subjectID: 100, object: "radical", level: 1, meaning: "Ground")
        ]
        await sut.loadWhenPresented()
        XCTAssertEqual(sut.state, .empty)
        XCTAssertTrue(sut.isDailyLessonAllowanceExhausted)

        repository.studySettings = StudySettingsSnapshot(
            autoplayAudio: false, lessonBatchSize: 3, maximumDailyLessons: 2,
            undoButtonEnabled: true, lastSyncDate: nil
        )
        repository.mockQueue = repository.availableQueue
        await sut.loadWhenPresented()
        XCTAssertEqual(sut.state, .studying)
        XCTAssertFalse(sut.isDailyLessonAllowanceExhausted)
        let savedSession = repository.lessonSession
        let reads = repository.fetchLessonQueueCallCount

        repository.mockQueue = []
        repository.studySettings = StudySettingsSnapshot(
            autoplayAudio: false, lessonBatchSize: 3, maximumDailyLessons: 0,
            undoButtonEnabled: true, lastSyncDate: nil
        )
        await sut.loadWhenPresented()
        XCTAssertEqual(sut.state, .studying)
        XCTAssertEqual(sut.currentSubject?.id, 100)
        XCTAssertEqual(repository.lessonSession, savedSession)
        XCTAssertEqual(repository.fetchLessonQueueCallCount, reads)
        XCTAssertTrue(repository.attemptedLessonAssignmentIDs.isEmpty)
    }

    func test_startPickedLessons_usesPersistedAdvancedInterleavePreference() async {
        repository.studySettings = StudySettingsSnapshot(
            autoplayAudio: false,
            lessonBatchSize: 5,
            maximumDailyLessons: 15,
            interleaveAdvancedLessons: false,
            reviewSRSUpdateIndicator: true,
            reviewPresentationOrder: .shuffled,
            undoButtonEnabled: true,
            lastSyncDate: nil
        )
        repository.mockQueue = [
            makeLessonQueueItem(assignmentID: 40, subjectID: 98, object: "radical", level: 1, meaning: "Ground")
        ]
        repository.availableQueue = [
            makeLessonQueueItem(assignmentID: 40, subjectID: 98, object: "radical", level: 1, meaning: "Ground"),
            makeLessonQueueItem(assignmentID: 41, subjectID: 99, object: "radical", level: 1, meaning: "Line"),
            makeLessonQueueItem(assignmentID: 42, subjectID: 100, object: "kanji", level: 1, meaning: "School")
        ]

        await sut.load()
        await sut.loadLessonPicker()
        sut.selectAllAvailableLessons()
        await sut.startPickedLessons()

        XCTAssertFalse(sut.interleaveLessons)
        XCTAssertEqual(sut.currentSubject?.id, 98)
        await sut.showNextStudySubject()
        XCTAssertEqual(sut.currentSubject?.id, 99)
        await sut.showNextStudySubject()
        XCTAssertEqual(sut.currentSubject?.id, 100)
    }

    func test_loadAndNavigate_resolvesComponentsAndExamplesForCurrentStudySubject() async {
        repository.mockQueue = [
            LessonQueueItemSnapshot(
                assignmentID: 40,
                subject: SubjectSnapshot(
                    id: 100,
                    object: "kanji",
                    characters: "校",
                    slug: "school",
                    level: 1,
                    meanings: [MeaningSnapshot(meaning: "School", primary: true, acceptedAnswer: true)],
                    readings: [],
                    componentSubjectIDs: [201],
                    amalgamationSubjectIDs: [301]
                )
            ),
            LessonQueueItemSnapshot(
                assignmentID: 41,
                subject: SubjectSnapshot(
                    id: 101,
                    object: "vocabulary",
                    characters: "林",
                    slug: "woods",
                    level: 1,
                    meanings: [MeaningSnapshot(meaning: "Woods", primary: true, acceptedAnswer: true)],
                    readings: [],
                    componentSubjectIDs: [202]
                )
            )
        ]
        repository.relatedSubjects = [
            SubjectSnapshot(
                id: 201,
                object: "radical",
                characters: "木",
                slug: "tree",
                level: 1,
                meanings: [MeaningSnapshot(meaning: "Tree", primary: true, acceptedAnswer: true)],
                readings: []
            ),
            SubjectSnapshot(
                id: 301,
                object: "vocabulary",
                characters: "学校",
                slug: "school",
                level: 1,
                meanings: [MeaningSnapshot(meaning: "School", primary: true, acceptedAnswer: true)],
                readings: []
            ),
            SubjectSnapshot(
                id: 202,
                object: "kanji",
                characters: "木",
                slug: "tree",
                level: 1,
                meanings: [MeaningSnapshot(meaning: "Tree", primary: true, acceptedAnswer: true)],
                readings: []
            )
        ]

        await sut.load()

        XCTAssertEqual(sut.relatedComponents.map(\.id), [201])
        XCTAssertEqual(sut.relatedExamples.map(\.id), [301])
        XCTAssertEqual(sut.relatedComponentsState.ownerFamily, .kanjiComponents)
        XCTAssertEqual(sut.relatedExamplesState.ownerFamily, .kanjiExamples)

        await sut.showNextStudySubject()

        XCTAssertEqual(sut.relatedComponents.map(\.id), [202])
        XCTAssertTrue(sut.relatedExamples.isEmpty)
        XCTAssertEqual(sut.relatedComponentsState.ownerFamily, .vocabularyComponents)
        XCTAssertNil(sut.relatedExamplesState.ownerFamily)
    }

    func test_loadRelatedContent_componentsSucceedExamplesFail_retainsComponentsAndScopesRetry() async {
        let controlledRepository = ControlledLessonRelationshipRepository(
            queue: [
                makeRelationshipQueueItem(
                    assignmentID: 40,
                    subjectID: 100,
                    componentIDs: [201],
                    exampleIDs: [301]
                )
            ]
        )
        sut = LessonSessionViewModel(
            repository: controlledRepository,
            studyMaterialRepository: studyMaterialRepository
        )

        let loadTask = Task { await sut.load() }
        await controlledRepository.waitForRequest(ids: [201])
        await controlledRepository.waitForRequest(ids: [301])
        await controlledRepository.resolveRequest(
            ids: [201],
            subjects: [makeRelatedSubject(id: 201, object: "radical", characters: "木")]
        )
        await controlledRepository.failRequest(ids: [301], message: "Examples are offline")
        await loadTask.value

        XCTAssertEqual(sut.relatedComponentsState.status, .loaded)
        XCTAssertEqual(sut.relatedComponentsState.subjects.map(\.id), [201])
        XCTAssertEqual(sut.relatedExamplesState.status, .failed)
        XCTAssertEqual(sut.relatedExamplesState.subjects.map(\.id), [])
        XCTAssertEqual(sut.relatedExamplesState.missingSubjectIDs, [301])

        let retryTask = Task { await sut.retryRelatedContent(.examples) }
        await controlledRepository.waitForRequest(ids: [301], occurrence: 2)

        XCTAssertEqual(sut.relatedComponentsState.status, .loaded)
        XCTAssertEqual(sut.relatedComponentsState.subjects.map(\.id), [201])
        XCTAssertEqual(sut.relatedExamplesState.status, .loading)

        await controlledRepository.resolveRequest(
            ids: [301],
            occurrence: 2,
            subjects: [makeRelatedSubject(id: 301, object: "vocabulary", characters: "学校")]
        )
        await retryTask.value

        XCTAssertEqual(sut.relatedComponentsState.subjects.map(\.id), [201])
        XCTAssertEqual(sut.relatedExamplesState.status, .loaded)
        XCTAssertEqual(sut.relatedExamplesState.subjects.map(\.id), [301])
        let requestedIDs = await controlledRepository.requestedIDs()
        XCTAssertEqual(requestedIDs.count { $0 == [201] }, 1)
        XCTAssertEqual(requestedIDs.count { $0 == [301] }, 2)
    }

    func test_loadRelatedContent_examplesSucceedComponentsFail_retainsExamplesAndScopesRetry() async {
        let controlledRepository = ControlledLessonRelationshipRepository(
            queue: [
                makeRelationshipQueueItem(
                    assignmentID: 40,
                    subjectID: 100,
                    componentIDs: [201],
                    exampleIDs: [301]
                )
            ]
        )
        sut = LessonSessionViewModel(
            repository: controlledRepository,
            studyMaterialRepository: studyMaterialRepository
        )

        let loadTask = Task { await sut.load() }
        await controlledRepository.waitForRequest(ids: [201])
        await controlledRepository.waitForRequest(ids: [301])
        await controlledRepository.failRequest(ids: [201], message: "Components are offline")
        await controlledRepository.resolveRequest(
            ids: [301],
            subjects: [makeRelatedSubject(id: 301, object: "vocabulary", characters: "学校")]
        )
        await loadTask.value

        XCTAssertEqual(sut.relatedComponentsState.status, .failed)
        XCTAssertEqual(sut.relatedComponentsState.missingSubjectIDs, [201])
        XCTAssertEqual(sut.relatedExamplesState.status, .loaded)
        XCTAssertEqual(sut.relatedExamplesState.subjects.map(\.id), [301])

        let retryTask = Task { await sut.retryRelatedContent(.components) }
        await controlledRepository.waitForRequest(ids: [201], occurrence: 2)

        XCTAssertEqual(sut.relatedExamplesState.status, .loaded)
        XCTAssertEqual(sut.relatedExamplesState.subjects.map(\.id), [301])

        await controlledRepository.resolveRequest(
            ids: [201],
            occurrence: 2,
            subjects: [makeRelatedSubject(id: 201, object: "radical", characters: "木")]
        )
        await retryTask.value

        XCTAssertEqual(sut.relatedComponentsState.status, .loaded)
        XCTAssertEqual(sut.relatedComponentsState.subjects.map(\.id), [201])
        XCTAssertEqual(sut.relatedExamplesState.subjects.map(\.id), [301])
    }

    func test_loadRelatedContent_declaredIDsResolvePartially_preservesOrderAndReportsMissingCount() async {
        let controlledRepository = ControlledLessonRelationshipRepository(
            queue: [
                makeRelationshipQueueItem(
                    assignmentID: 40,
                    subjectID: 100,
                    componentIDs: [203, 201, 202],
                    exampleIDs: []
                )
            ]
        )
        sut = LessonSessionViewModel(
            repository: controlledRepository,
            studyMaterialRepository: studyMaterialRepository
        )

        let loadTask = Task { await sut.load() }
        await controlledRepository.waitForRequest(ids: [203, 201, 202])
        let tree = makeRelatedSubject(id: 201, object: "radical", characters: "木")
        await controlledRepository.resolveRequest(
            ids: [203, 201, 202],
            subjects: [
                makeRelatedSubject(id: 202, object: "radical", characters: "交"),
                makeRelatedSubject(id: 999, object: "radical", characters: "外"),
                tree,
                tree
            ]
        )
        await loadTask.value

        XCTAssertEqual(sut.relatedComponentsState.status, .partial)
        XCTAssertEqual(sut.relatedComponentsState.subjects.map(\.id), [201, 202])
        XCTAssertEqual(sut.relatedComponentsState.missingSubjectIDs, [203])
        XCTAssertEqual(sut.relatedComponentsState.missingCount, 1)
        XCTAssertEqual(sut.relatedExamplesState.status, .idle)
    }

    func test_retryRelatedFamily_requestsOnlyMissingIDsAndPreservesSiblingState() async {
        let controlledRepository = ControlledLessonRelationshipRepository(
            queue: [
                makeRelationshipQueueItem(
                    assignmentID: 40,
                    subjectID: 100,
                    componentIDs: [201, 202],
                    exampleIDs: [301]
                )
            ]
        )
        sut = LessonSessionViewModel(
            repository: controlledRepository,
            studyMaterialRepository: studyMaterialRepository
        )

        let loadTask = Task { await sut.load() }
        await controlledRepository.waitForRequest(ids: [201, 202])
        await controlledRepository.waitForRequest(ids: [301])
        await controlledRepository.resolveRequest(
            ids: [201, 202],
            subjects: [makeRelatedSubject(id: 201, object: "radical", characters: "木")]
        )
        await controlledRepository.resolveRequest(
            ids: [301],
            subjects: [makeRelatedSubject(id: 301, object: "vocabulary", characters: "学校")]
        )
        await loadTask.value

        await controlledRepository.rejectRequests(ids: [202], afterAllowedCount: 1)
        let firstRetryTask = Task { await sut.retryRelatedContent(.components) }
        await controlledRepository.waitForRequest(ids: [202])
        let secondRetryTask = Task { await sut.retryRelatedContent(.components) }
        await secondRetryTask.value

        XCTAssertEqual(sut.relatedComponentsState.status, .loading)
        XCTAssertEqual(sut.relatedComponentsState.subjects.map(\.id), [201])
        XCTAssertEqual(sut.relatedExamplesState.status, .loaded)
        XCTAssertEqual(sut.relatedExamplesState.subjects.map(\.id), [301])
        let requestsWhileFirstRetryIsHeld = await controlledRepository.requestedIDs()
        XCTAssertEqual(requestsWhileFirstRetryIsHeld.count { $0 == [202] }, 1)

        await controlledRepository.resolveRequest(
            ids: [202],
            subjects: [makeRelatedSubject(id: 202, object: "radical", characters: "交")]
        )
        await firstRetryTask.value

        XCTAssertEqual(sut.relatedComponentsState.status, .loaded)
        XCTAssertEqual(sut.relatedComponentsState.subjects.map(\.id), [201, 202])
        XCTAssertEqual(sut.relatedExamplesState.subjects.map(\.id), [301])
        let requestedIDs = await controlledRepository.requestedIDs()
        XCTAssertEqual(requestedIDs.count { $0 == [201, 202] }, 1)
        XCTAssertEqual(requestedIDs.count { $0 == [301] }, 1)
        XCTAssertEqual(requestedIDs.count { $0 == [202] }, 1)
    }

    func test_loadRelatedContent_afterAToBToA_olderAGenerationCannotOverwriteNewerA() async {
        let controlledRepository = ControlledLessonRelationshipRepository(
            queue: [
                makeRelationshipQueueItem(
                    assignmentID: 40,
                    subjectID: 100,
                    componentIDs: [201],
                    exampleIDs: []
                ),
                makeRelationshipQueueItem(
                    assignmentID: 41,
                    subjectID: 101,
                    componentIDs: [202],
                    exampleIDs: []
                )
            ]
        )
        sut = LessonSessionViewModel(
            repository: controlledRepository,
            studyMaterialRepository: studyMaterialRepository
        )

        let initialLoadTask = Task { await sut.load() }
        await controlledRepository.waitForRequest(ids: [201])
        XCTAssertFalse(sut.canStudyNextSubject)
        await controlledRepository.failRequest(ids: [201], message: "Components are offline")
        await initialLoadTask.value
        XCTAssertTrue(sut.canStudyNextSubject)

        // The initial load owns navigation. A retry can still be in flight when we leave A.
        let retryTask = Task { await sut.retryRelatedContent(.components) }
        await controlledRepository.waitForRequest(ids: [201], occurrence: 2)

        let nextTask = Task { await sut.showNextStudySubject() }
        await controlledRepository.waitForRequest(ids: [202])
        await controlledRepository.resolveRequest(
            ids: [202],
            subjects: [makeRelatedSubject(id: 202, object: "radical", characters: "乙")]
        )
        await nextTask.value

        let previousTask = Task { await sut.showPreviousStudySubject() }
        await controlledRepository.waitForRequest(ids: [201], occurrence: 3)
        await controlledRepository.resolveRequest(
            ids: [201],
            occurrence: 3,
            subjects: [makeRelatedSubject(id: 201, object: "radical", characters: "新")]
        )
        await previousTask.value

        XCTAssertEqual(sut.currentSubject?.id, 100)
        XCTAssertEqual(sut.relatedComponentsState.subjects.map(\.characters), ["新"])

        await controlledRepository.resolveRequest(
            ids: [201],
            occurrence: 2,
            subjects: [makeRelatedSubject(id: 201, object: "radical", characters: "古")]
        )
        await retryTask.value

        XCTAssertEqual(sut.currentSubject?.id, 100)
        XCTAssertEqual(sut.relatedComponentsState.subjects.map(\.characters), ["新"])
    }

    func test_startQuiz_withLoadedRelationships_retainsSnapshotAndDoesNotRefetch() async {
        let controlledRepository = ControlledLessonRelationshipRepository(
            queue: [
                makeRelationshipQueueItem(
                    assignmentID: 40,
                    subjectID: 100,
                    componentIDs: [201],
                    exampleIDs: [301]
                )
            ]
        )
        sut = LessonSessionViewModel(
            repository: controlledRepository,
            studyMaterialRepository: studyMaterialRepository
        )

        let loadTask = Task { await sut.load() }
        await controlledRepository.waitForRequest(ids: [201])
        await controlledRepository.waitForRequest(ids: [301])
        await controlledRepository.resolveRequest(
            ids: [201],
            subjects: [makeRelatedSubject(id: 201, object: "radical", characters: "木")]
        )
        await controlledRepository.resolveRequest(
            ids: [301],
            subjects: [makeRelatedSubject(id: 301, object: "vocabulary", characters: "学校")]
        )
        await loadTask.value
        let componentsBeforeQuiz = sut.relatedComponentsState
        let examplesBeforeQuiz = sut.relatedExamplesState
        let relationshipRequestsBeforeQuiz = await controlledRepository.requestedIDs()

        await sut.startQuiz()
        let relationshipRequestsAfterQuiz = await controlledRepository.requestedIDs()
        let attemptedCompletions = await controlledRepository.attemptedLessonAssignmentIDs()

        XCTAssertEqual(sut.state, .quizzing)
        XCTAssertEqual(sut.relatedComponentsState, componentsBeforeQuiz)
        XCTAssertEqual(sut.relatedExamplesState, examplesBeforeQuiz)
        XCTAssertEqual(relationshipRequestsAfterQuiz, relationshipRequestsBeforeQuiz)
        XCTAssertTrue(attemptedCompletions.isEmpty)
    }

    func test_lessonAndReplay_keepAPIContextWithoutLoadingUsagePatternsByDefault() async throws {
        let sentence = ContextSentence(en: "I go to school.", ja: "学校に行く。")
        let subject = makeVocabularySubject(id: 102, contextSentences: [sentence])
        repository.mockQueue = [LessonQueueItemSnapshot(assignmentID: 44, subject: subject)]
        let replay = LessonSessionViewModel(
            repository: repository,
            studyMaterialRepository: studyMaterialRepository,
            contentReplayRequest: LessonContentReplayRequest(
                orderedSubjectIDs: [subject.id], subjects: [subject]
            )
        )

        for model in [try XCTUnwrap(sut), replay] {
            let observation = model.$isUsagePatternsLoading.sink { XCTAssertFalse($0) }
            await model.load()
            await model.loadUsagePatterns()
            observation.cancel()

            XCTAssertEqual(model.currentSubject?.contextSentences, [sentence])
            XCTAssertTrue(model.usagePatterns.isEmpty)
            XCTAssertNil(model.selectedUsagePattern)
            XCTAssertNil(model.usagePatternsError)
        }
    }

    func test_load_vocabularyPublishesAndSelectsUsagePatterns() async {
        let usagePatternRepository = MockUsagePatternRepository()
        usagePatternRepository.patternsBySubjectID[102] = [
            UsagePattern(
                name: "学校で〜",
                combinations: [
                    UsageCombination(japanese: "学校で学ぶ", meaning: "to learn at school")
                ]
            ),
            UsagePattern(
                name: "学校の〜",
                combinations: [
                    UsageCombination(japanese: "学校の先生", meaning: "schoolteacher")
                ]
            )
        ]
        repository.mockQueue = [
            LessonQueueItemSnapshot(
                assignmentID: 44,
                subject: SubjectSnapshot(
                    id: 102,
                    object: "vocabulary",
                    characters: "学校",
                    slug: "school",
                    level: 1,
                    meanings: [MeaningSnapshot(meaning: "School", primary: true, acceptedAnswer: true)],
                    readings: [ReadingSnapshot(reading: "がっこう", primary: true, acceptedAnswer: true)]
                )
            )
        ]
        sut = LessonSessionViewModel(
            repository: repository,
            studyMaterialRepository: studyMaterialRepository,
            usagePatternRepository: usagePatternRepository
        )

        await sut.load()

        XCTAssertEqual(usagePatternRepository.fetchedSubjectIDs, [102])
        XCTAssertEqual(sut.usagePatterns.map(\.name), ["学校で〜", "学校の〜"])
        XCTAssertEqual(sut.selectedUsagePattern?.name, "学校で〜")

        sut.selectUsagePattern(named: "学校の〜")

        XCTAssertEqual(sut.selectedUsagePattern?.combinations.first?.japanese, "学校の先生")
    }

    func test_loadUsagePatterns_whenOlderRetryFinishesLast_preservesNewerResult() async {
        let initialPattern = UsagePattern(
            name: "学校で〜",
            combinations: [UsageCombination(japanese: "学校で学ぶ", meaning: "learn at school")]
        )
        let stalePattern = UsagePattern(
            name: "学校の〜",
            combinations: [UsageCombination(japanese: "学校の先生", meaning: "schoolteacher")]
        )
        let recoveredPattern = UsagePattern(
            name: "学校から〜",
            combinations: [UsageCombination(japanese: "学校から帰る", meaning: "return from school")]
        )
        let usagePatternRepository = ControlledUsagePatternRepository(
            initialPatterns: [initialPattern]
        )
        repository.mockQueue = [
            LessonQueueItemSnapshot(
                assignmentID: 44,
                subject: SubjectSnapshot(
                    id: 102,
                    object: "vocabulary",
                    characters: "学校",
                    slug: "school",
                    level: 1,
                    meanings: [MeaningSnapshot(meaning: "School", primary: true, acceptedAnswer: true)],
                    readings: [ReadingSnapshot(reading: "がっこう", primary: true, acceptedAnswer: true)]
                )
            )
        ]
        sut = LessonSessionViewModel(
            repository: repository,
            studyMaterialRepository: studyMaterialRepository,
            usagePatternRepository: usagePatternRepository
        )
        await sut.load()

        let olderRetry = Task { await sut.loadUsagePatterns() }
        await usagePatternRepository.waitForRequest(2)
        let newerRetry = Task { await sut.loadUsagePatterns() }
        await usagePatternRepository.waitForRequest(3)

        await usagePatternRepository.resolveRequest(3, with: .success([recoveredPattern]))
        await newerRetry.value
        await usagePatternRepository.resolveRequest(2, with: .success([stalePattern]))
        await olderRetry.value

        XCTAssertEqual(sut.usagePatterns, [recoveredPattern])
        XCTAssertEqual(sut.selectedUsagePattern, recoveredPattern)
        XCTAssertNil(sut.usagePatternsError)
        XCTAssertFalse(sut.isUsagePatternsLoading)
    }

    func test_loadUsagePatterns_whenCurrentRequestIsCancelled_clearsLoadingWithoutPublishing() async {
        let initialPattern = UsagePattern(name: "学校で〜", combinations: [])
        let stalePattern = UsagePattern(name: "学校の〜", combinations: [])
        let usagePatternRepository = ControlledUsagePatternRepository(
            initialPatterns: [initialPattern]
        )
        repository.mockQueue = [
            LessonQueueItemSnapshot(assignmentID: 44, subject: makeVocabularySubject(id: 102))
        ]
        sut = LessonSessionViewModel(
            repository: repository,
            studyMaterialRepository: studyMaterialRepository,
            usagePatternRepository: usagePatternRepository
        )
        await sut.load()

        let retry = Task { await sut.loadUsagePatterns() }
        await usagePatternRepository.waitForRequest(2)

        retry.cancel()
        await usagePatternRepository.resolveRequest(2, with: .success([stalePattern]))
        await retry.value

        XCTAssertFalse(sut.isUsagePatternsLoading)
        XCTAssertTrue(sut.usagePatterns.isEmpty)
        XCTAssertNil(sut.selectedUsagePattern)
        XCTAssertNil(sut.usagePatternsError)
    }

    func test_showNextStudySubject_whenVocabularyRequestIsHeld_clearsPatternsForNonVocabulary() async {
        let initialPattern = UsagePattern(name: "学校で〜", combinations: [])
        let stalePattern = UsagePattern(name: "学校の〜", combinations: [])
        let usagePatternRepository = ControlledUsagePatternRepository(
            initialPatterns: [initialPattern]
        )
        repository.mockQueue = [
            LessonQueueItemSnapshot(assignmentID: 44, subject: makeVocabularySubject(id: 102)),
            makeLessonQueueItem(
                assignmentID: 45,
                subjectID: 103,
                object: "radical",
                level: 1,
                meaning: "Ground"
            )
        ]
        sut = LessonSessionViewModel(
            repository: repository,
            studyMaterialRepository: studyMaterialRepository,
            usagePatternRepository: usagePatternRepository
        )
        await sut.load()

        let heldRetry = Task { await sut.loadUsagePatterns() }
        await usagePatternRepository.waitForRequest(2)

        await sut.showNextStudySubject()
        await usagePatternRepository.resolveRequest(2, with: .success([stalePattern]))
        await heldRetry.value

        XCTAssertEqual(sut.currentSubject?.object, "radical")
        XCTAssertFalse(sut.isUsagePatternsLoading)
        XCTAssertTrue(sut.usagePatterns.isEmpty)
        XCTAssertNil(sut.selectedUsagePattern)
        XCTAssertNil(sut.usagePatternsError)
    }

    func test_finishContentReplay_whenVocabularyRequestIsHeld_clearsAndRejectsResult() async {
        let subject = makeVocabularySubject(id: 102)
        let initialPattern = UsagePattern(name: "学校で〜", combinations: [])
        let stalePattern = UsagePattern(name: "学校の〜", combinations: [])
        let usagePatternRepository = ControlledUsagePatternRepository(
            initialPatterns: [initialPattern]
        )
        sut = LessonSessionViewModel(
            repository: repository,
            studyMaterialRepository: studyMaterialRepository,
            usagePatternRepository: usagePatternRepository,
            contentReplayRequest: LessonContentReplayRequest(
                orderedSubjectIDs: [subject.id],
                subjects: [subject]
            )
        )
        await sut.load()

        let heldRetry = Task { await sut.loadUsagePatterns() }
        await usagePatternRepository.waitForRequest(2)

        sut.finishContentReplay()
        await usagePatternRepository.resolveRequest(2, with: .success([stalePattern]))
        await heldRetry.value

        XCTAssertEqual(sut.state, .complete)
        XCTAssertFalse(sut.isUsagePatternsLoading)
        XCTAssertTrue(sut.usagePatterns.isEmpty)
        XCTAssertNil(sut.selectedUsagePattern)
        XCTAssertNil(sut.usagePatternsError)
    }

    func test_load_loadsStudyMaterialForCurrentStudySubject() async {
        repository.mockQueue = [
            LessonQueueItemSnapshot(
                assignmentID: 42,
                subject: SubjectSnapshot(
                    id: 100,
                    object: "kanji",
                    characters: "校",
                    slug: "school",
                    level: 1,
                    meanings: [MeaningSnapshot(meaning: "School", primary: true, acceptedAnswer: true)],
                    readings: [ReadingSnapshot(reading: "こう", primary: true, acceptedAnswer: true)]
                )
            )
        ]
        studyMaterialRepository.materialsBySubjectID[100] = StudyMaterialSnapshot(
            subjectID: 100,
            meaningNote: "Picture the old school gate.",
            readingNote: "Recall the school bell.",
            meaningSynonyms: ["Academy"],
            updatedAt: Date(timeIntervalSince1970: 1)
        )

        await sut.load()

        XCTAssertEqual(sut.studyMaterial?.meaningNote, "Picture the old school gate.")
        XCTAssertEqual(sut.studyMaterial?.readingNote, "Recall the school bell.")
        XCTAssertEqual(sut.studyMaterial?.meaningSynonyms, ["Academy"])
        XCTAssertEqual(studyMaterialRepository.fetchedSubjectIDs, [100])
        XCTAssertEqual(studyMaterialRepository.syncCallCount, 0)
    }

    func test_quizActionAvailability_whenAnswerChanges_keepsBlankSubmissionInactiveAndContinueActive() async {
        repository.mockQueue = [
            makeLessonQueueItem(
                assignmentID: 43,
                subjectID: 101,
                object: "radical",
                level: 1,
                meaning: "Ground"
            )
        ]

        await sut.load()
        await sut.startQuiz()

        XCTAssertFalse(sut.canSubmitCurrentAnswer)
        XCTAssertFalse(sut.canPerformPrimaryQuizAction)

        sut.userAnswer = "  \n "
        XCTAssertFalse(sut.canSubmitCurrentAnswer)
        XCTAssertFalse(sut.canPerformPrimaryQuizAction)

        sut.userAnswer = "Ground"
        XCTAssertTrue(sut.canSubmitCurrentAnswer)
        XCTAssertTrue(sut.canPerformPrimaryQuizAction)
        await sut.submitCurrentAnswer()

        XCTAssertFalse(sut.canSubmitCurrentAnswer)
        XCTAssertTrue(sut.isAwaitingCorrectAdvance)
        XCTAssertTrue(sut.canPerformPrimaryQuizAction)
    }

    func test_canAcceptAnswerInput_afterSameStatePromptTransitions_returnsTrueOnlyForAnswerablePrompt() async {
        repository.mockQueue = [
            makeLessonQueueItem(
                assignmentID: 43,
                subjectID: 101,
                object: "kanji",
                level: 1,
                meaning: "School",
                readings: [
                    ReadingSnapshot(
                        reading: "こう",
                        primary: true,
                        acceptedAnswer: true,
                        type: "onyomi"
                    )
                ]
            )
        ]

        await sut.load()
        await sut.startQuiz()

        XCTAssertTrue(sut.canAcceptAnswerInput)
        sut.userAnswer = "School"
        await sut.submitCurrentAnswer()
        XCTAssertFalse(sut.canAcceptAnswerInput)

        await sut.continueAfterCorrectAnswer()

        XCTAssertEqual(sut.state, .quizzing)
        XCTAssertEqual(sut.questionLabel, "Reading")
        XCTAssertEqual(sut.feedback, .none)
        XCTAssertTrue(sut.canAcceptAnswerInput)

        sut.userAnswer = "wrong"
        await sut.submitCurrentAnswer()
        XCTAssertFalse(sut.canAcceptAnswerInput)

        await sut.continueAfterIncorrectAnswer()

        XCTAssertEqual(sut.state, .quizzing)
        XCTAssertEqual(sut.feedback, .none)
        XCTAssertTrue(sut.canAcceptAnswerInput)
        XCTAssertTrue(repository.attemptedLessonAssignmentIDs.isEmpty)
    }

    func test_submitCurrentAnswer_whenMeaningMatchesUserSynonym_acceptsAnswer() async {
        repository.mockQueue = [
            LessonQueueItemSnapshot(
                assignmentID: 43,
                subject: SubjectSnapshot(
                    id: 101,
                    object: "radical",
                    characters: "一",
                    slug: "ground",
                    level: 1,
                    meanings: [MeaningSnapshot(meaning: "Ground", primary: true, acceptedAnswer: true)],
                    readings: []
                )
            )
        ]
        studyMaterialRepository.materialsBySubjectID[101] = StudyMaterialSnapshot(
            subjectID: 101,
            meaningNote: nil,
            readingNote: nil,
            meaningSynonyms: ["Floor"],
            updatedAt: Date(timeIntervalSince1970: 1)
        )

        await sut.load()
        await sut.startQuiz()
        sut.userAnswer = "floor"
        await sut.submitCurrentAnswer()

        XCTAssertEqual(sut.feedback, .correct)
        XCTAssertEqual(sut.state, .quizzing)
        XCTAssertEqual(sut.questionLabel, "Radical Name")
        XCTAssertEqual(sut.primaryQuizActionTitle, "Continue")
        XCTAssertTrue(repository.completedLessonAssignmentIDs.isEmpty)

        await sut.continueAfterCorrectAnswer()

        XCTAssertEqual(sut.state, .complete)
        XCTAssertEqual(repository.completedLessonAssignmentIDs, [43])
    }

    func test_submitCurrentAnswer_whenMeaningSynonymsCannotLoad_keepsAnswerUngradedUntilRetrySucceeds() async {
        repository.mockQueue = [
            LessonQueueItemSnapshot(
                assignmentID: 43,
                subject: SubjectSnapshot(
                    id: 101,
                    object: "radical",
                    characters: "一",
                    slug: "ground",
                    level: 1,
                    meanings: [MeaningSnapshot(meaning: "Ground", primary: true, acceptedAnswer: true)],
                    readings: []
                )
            )
        ]
        studyMaterialRepository.error = NSError(
            domain: "LessonMeaningSynonymLookup",
            code: 1,
            userInfo: [NSLocalizedDescriptionKey: "Study materials are unavailable."]
        )

        await sut.load()
        await sut.startQuiz()
        sut.userAnswer = "floor"
        await sut.submitCurrentAnswer()

        XCTAssertEqual(sut.state, .quizzing)
        XCTAssertEqual(sut.feedback, .none)
        XCTAssertEqual(sut.userAnswer, "floor")
        XCTAssertTrue(sut.canAcceptAnswerInput)
        XCTAssertEqual(sut.primaryQuizActionTitle, "Retry Check")
        XCTAssertEqual(
            sut.answerLookupErrorMessage,
            "Meaning synonyms couldn’t be checked. Study materials are unavailable. Your answer remains editable."
        )
        XCTAssertNil(repository.lessonSession?.gradedCorrectAnswer)
        XCTAssertNil(repository.lessonSession?.gradedIncorrectAnswer)
        XCTAssertTrue(repository.attemptedLessonAssignmentIDs.isEmpty)

        studyMaterialRepository.error = nil
        studyMaterialRepository.materialsBySubjectID[101] = StudyMaterialSnapshot(
            subjectID: 101,
            meaningNote: nil,
            readingNote: nil,
            meaningSynonyms: ["Floor"],
            updatedAt: Date(timeIntervalSince1970: 1)
        )
        await sut.submitCurrentAnswer()

        XCTAssertEqual(sut.feedback, .correct)
        XCTAssertEqual(sut.userAnswer, "floor")
        XCTAssertTrue(sut.isAwaitingCorrectAdvance)
        XCTAssertNil(sut.answerLookupErrorMessage)
        XCTAssertTrue(repository.attemptedLessonAssignmentIDs.isEmpty)
    }

    func test_startQuiz_whileMeaningRetryIsHeld_serializesLookupAndGradesSynonymOnceAfterReady() async {
        repository.mockQueue = [
            makeLessonQueueItem(
                assignmentID: 43,
                subjectID: 101,
                object: "radical",
                level: 1,
                meaning: "Ground"
            )
        ]
        let controlledStudyMaterials = ControlledLessonStudyMaterialRepository()
        sut = LessonSessionViewModel(
            repository: repository,
            studyMaterialRepository: controlledStudyMaterials
        )

        let loadTask = Task { await sut.load() }
        await controlledStudyMaterials.waitForRequest(1)

        XCTAssertEqual(sut.state, .studying)
        XCTAssertTrue(sut.isStudyMaterialLoading)

        let earlyStart = await sut.startQuiz()
        XCTAssertEqual(earlyStart, .unavailable)
        await controlledStudyMaterials.resolveRequest(1, with: .failure("Study materials are unavailable."))
        await loadTask.value
        let retry = Task { await sut.loadStudyMaterial() }
        await controlledStudyMaterials.waitForRequest(2)

        let enteredQuiz = expectation(description: "Quiz appears while material retry is pending")
        let observation = sut.$state.first { $0 == .quizzing }.sink { _ in enteredQuiz.fulfill() }
        defer { observation.cancel() }
        let startQuizTask = Task { await sut.startQuiz() }
        await fulfillment(of: [enteredQuiz], timeout: 5)

        let owner = LessonMeaningAnswerSourceOwner(assignmentID: 43, subjectID: 101)
        XCTAssertEqual(sut.meaningAnswerSourceReadiness, .pending(owner))
        sut.userAnswer = "floor"
        XCTAssertFalse(sut.canAcceptAnswerInput)
        XCTAssertFalse(sut.canSubmitCurrentAnswer)
        XCTAssertFalse(sut.canPerformPrimaryQuizAction)
        XCTAssertEqual(sut.primaryQuizActionTitle, "Loading Answers...")

        let firstHeldActivation = Task { @MainActor [sut] in
            await sut?.submitCurrentAnswer()
        }
        let repeatedHeldActivation = Task { @MainActor [sut] in
            await sut?.submitCurrentAnswer()
        }
        await firstHeldActivation.value
        await repeatedHeldActivation.value

        let heldRequestCount = await controlledStudyMaterials.requestCount()
        XCTAssertEqual(heldRequestCount, 2, "Quiz entry must reuse the single in-flight retry")
        XCTAssertEqual(sut.feedback, .none)
        XCTAssertNil(repository.lessonSession?.gradedCorrectAnswer)
        XCTAssertNil(repository.lessonSession?.gradedIncorrectAnswer)
        XCTAssertTrue(repository.attemptedLessonAssignmentIDs.isEmpty)

        await controlledStudyMaterials.resolveRequest(
            2,
            with: .success(
                StudyMaterialSnapshot(
                    subjectID: 101,
                    meaningNote: nil,
                    readingNote: nil,
                    meaningSynonyms: ["Floor"],
                    updatedAt: Date(timeIntervalSince1970: 1)
                )
            )
        )
        await retry.value
        let transition = await startQuizTask.value
        XCTAssertEqual(transition, .beganQuiz)

        XCTAssertEqual(sut.meaningAnswerSourceReadiness, .ready(owner))
        XCTAssertEqual(sut.userAnswer, "floor")
        XCTAssertTrue(sut.canAcceptAnswerInput)
        XCTAssertTrue(sut.canSubmitCurrentAnswer)

        let firstReadyActivation = Task { @MainActor [sut] in
            await sut?.submitCurrentAnswer()
        }
        let repeatedReadyActivation = Task { @MainActor [sut] in
            await sut?.submitCurrentAnswer()
        }
        await firstReadyActivation.value
        await repeatedReadyActivation.value

        XCTAssertEqual(sut.feedback, .correct)
        XCTAssertTrue(sut.isAwaitingCorrectAdvance)
        XCTAssertEqual(repository.lessonSession?.gradedCorrectAnswer?.submittedAnswer, "floor")
        XCTAssertNil(repository.lessonSession?.gradedIncorrectAnswer)
        let finalRequestCount = await controlledStudyMaterials.requestCount()
        XCTAssertEqual(finalRequestCount, 2)
        XCTAssertTrue(repository.attemptedLessonAssignmentIDs.isEmpty)
    }

    func test_load_whenRestoredMeaningSourceFails_keepsDraftUngradedUntilRetryLoadsSynonym() async {
        repository.mockQueue = [
            makeLessonQueueItem(
                assignmentID: 43,
                subjectID: 101,
                object: "radical",
                level: 1,
                meaning: "Ground"
            )
        ]
        repository.lessonSession = LessonSessionSnapshot(
            remainingAssignmentIDs: [43],
            totalAssignmentCount: 1,
            phase: .quizzing,
            questionType: .meaning,
            quizPrompts: [
                LessonQuizPromptSnapshot(assignmentID: 43, questionType: .meaning)
            ],
            draftAnswer: "floor"
        )
        let controlledStudyMaterials = ControlledLessonStudyMaterialRepository()
        sut = LessonSessionViewModel(
            repository: repository,
            studyMaterialRepository: controlledStudyMaterials
        )

        let loadTask = Task { await sut.load() }
        await controlledStudyMaterials.waitForRequest(1)
        await controlledStudyMaterials.resolveRequest(
            1,
            with: .failure("Study materials are unavailable.")
        )
        await loadTask.value

        let owner = LessonMeaningAnswerSourceOwner(assignmentID: 43, subjectID: 101)
        XCTAssertEqual(
            sut.meaningAnswerSourceReadiness,
            .failed(owner, "Study materials are unavailable.")
        )
        XCTAssertEqual(sut.state, .quizzing)
        XCTAssertEqual(sut.userAnswer, "floor")
        XCTAssertEqual(sut.feedback, .none)
        XCTAssertTrue(sut.canAcceptAnswerInput)
        XCTAssertEqual(sut.primaryQuizActionTitle, "Retry Check")
        XCTAssertNil(repository.lessonSession?.gradedCorrectAnswer)
        XCTAssertNil(repository.lessonSession?.gradedIncorrectAnswer)

        let retryTask = Task { await sut.submitCurrentAnswer() }
        await controlledStudyMaterials.waitForRequest(2)
        let repeatedRetryTask = Task { await sut.submitCurrentAnswer() }
        await repeatedRetryTask.value

        XCTAssertTrue(sut.isCheckingAnswer)
        XCTAssertEqual(sut.meaningAnswerSourceReadiness, .pending(owner))
        XCTAssertFalse(sut.canAcceptAnswerInput)
        let heldRetryRequestCount = await controlledStudyMaterials.requestCount()
        XCTAssertEqual(heldRetryRequestCount, 2)
        XCTAssertNil(repository.lessonSession?.gradedCorrectAnswer)
        XCTAssertNil(repository.lessonSession?.gradedIncorrectAnswer)

        await controlledStudyMaterials.resolveRequest(
            2,
            with: .success(
                StudyMaterialSnapshot(
                    subjectID: 101,
                    meaningNote: nil,
                    readingNote: nil,
                    meaningSynonyms: ["Floor"],
                    updatedAt: Date(timeIntervalSince1970: 2)
                )
            )
        )
        await retryTask.value

        XCTAssertEqual(sut.meaningAnswerSourceReadiness, .ready(owner))
        XCTAssertEqual(sut.feedback, .correct)
        XCTAssertEqual(sut.userAnswer, "floor")
        XCTAssertTrue(sut.isAwaitingCorrectAdvance)
        XCTAssertEqual(repository.lessonSession?.gradedCorrectAnswer?.submittedAnswer, "floor")
        XCTAssertNil(repository.lessonSession?.gradedIncorrectAnswer)
        let finalRetryRequestCount = await controlledStudyMaterials.requestCount()
        XCTAssertEqual(finalRetryRequestCount, 2)
        XCTAssertTrue(repository.attemptedLessonAssignmentIDs.isEmpty)
    }

    func test_load_whenRealConsumedMeaningRestoreIsHeldThenFails_restoresMeaningForSynonymRetry() async {
        repository.mockQueue = [
            makeLessonQueueItem(
                assignmentID: 44,
                subjectID: 102,
                object: "kanji",
                level: 1,
                meaning: "School",
                readings: [
                    ReadingSnapshot(reading: "こう", primary: true, acceptedAnswer: true)
                ]
            )
        ]
        studyMaterialRepository.materialsBySubjectID[102] = StudyMaterialSnapshot(
            subjectID: 102,
            meaningNote: nil,
            readingNote: nil,
            meaningSynonyms: ["Academy"],
            updatedAt: Date(timeIntervalSince1970: 1)
        )

        await sut.load()
        await sut.startQuiz()
        sut.userAnswer = "Academy"
        await sut.submitCurrentAnswer()

        let readingPrompt = LessonQuizPromptSnapshot(
            assignmentID: 44,
            questionType: .reading
        )
        XCTAssertEqual(repository.lessonSession?.quizPrompts, [readingPrompt])
        XCTAssertEqual(
            repository.lessonSession?.gradedCorrectAnswer?.submittedAnswer,
            "Academy"
        )

        let controlledStudyMaterials = ControlledLessonStudyMaterialRepository()
        sut = LessonSessionViewModel(
            repository: repository,
            studyMaterialRepository: controlledStudyMaterials
        )
        let restoreTask = Task { await sut.load() }
        await controlledStudyMaterials.waitForRequest(1)

        XCTAssertEqual(sut.state, .loading)
        let restoreRequestedSubjectIDs = await controlledStudyMaterials.requestedSubjectIDs()
        XCTAssertEqual(restoreRequestedSubjectIDs, [102])

        await controlledStudyMaterials.resolveRequest(
            1,
            with: .failure("Study materials are unavailable.")
        )
        await restoreTask.value

        let owner = LessonMeaningAnswerSourceOwner(assignmentID: 44, subjectID: 102)
        XCTAssertEqual(
            sut.meaningAnswerSourceReadiness,
            .failed(owner, "Study materials are unavailable.")
        )
        XCTAssertEqual(sut.questionLabel, "Meaning")
        XCTAssertEqual(sut.userAnswer, "Academy")
        XCTAssertEqual(sut.feedback, .none)
        XCTAssertEqual(sut.primaryQuizActionTitle, "Retry Check")
        XCTAssertEqual(
            repository.lessonSession?.quizPrompts,
            [
                LessonQuizPromptSnapshot(assignmentID: 44, questionType: .meaning),
                readingPrompt
            ]
        )
        XCTAssertNil(repository.lessonSession?.gradedCorrectAnswer)

        let retryTask = Task { await sut.submitCurrentAnswer() }
        await controlledStudyMaterials.waitForRequest(2)
        await controlledStudyMaterials.resolveRequest(
            2,
            with: .success(
                StudyMaterialSnapshot(
                    subjectID: 102,
                    meaningNote: nil,
                    readingNote: nil,
                    meaningSynonyms: ["Academy"],
                    updatedAt: Date(timeIntervalSince1970: 2)
                )
            )
        )
        await retryTask.value

        XCTAssertEqual(sut.feedback, .correct)
        XCTAssertEqual(sut.userAnswer, "Academy")
        XCTAssertEqual(repository.lessonSession?.quizPrompts, [readingPrompt])
        XCTAssertEqual(
            repository.lessonSession?.gradedCorrectAnswer?.submittedAnswer,
            "Academy"
        )
        XCTAssertTrue(repository.attemptedLessonAssignmentIDs.isEmpty)
    }

    func test_showNextStudySubject_whenInitialMaterialFetchIsHeld_blocksUntilReadyThenPublishesNext() async {
        repository.mockQueue = [
            makeLessonQueueItem(
                assignmentID: 43,
                subjectID: 101,
                object: "radical",
                level: 1,
                meaning: "Ground"
            ),
            makeLessonQueueItem(
                assignmentID: 44,
                subjectID: 102,
                object: "radical",
                level: 1,
                meaning: "Direction"
            )
        ]
        let controlledStudyMaterials = ControlledLessonStudyMaterialRepository()
        sut = LessonSessionViewModel(
            repository: repository,
            studyMaterialRepository: controlledStudyMaterials
        )

        let loadTask = Task { await sut.load() }
        await controlledStudyMaterials.waitForRequest(1)
        XCTAssertEqual(sut.currentSubject?.id, 101)
        XCTAssertTrue(sut.isStudyNavigationInFlight)
        XCTAssertFalse(sut.canStudyNextSubject)

        await sut.showNextStudySubject()
        let heldRequestCount = await controlledStudyMaterials.requestCount()
        let firstRequestWasCancelled = await controlledStudyMaterials.wasRequestCancelled(1)
        XCTAssertEqual(heldRequestCount, 1)
        XCTAssertFalse(firstRequestWasCancelled)
        XCTAssertEqual(sut.currentSubject?.id, 101)
        XCTAssertTrue(sut.isStudyNavigationInFlight)
        XCTAssertNil(sut.studyMaterial)

        await controlledStudyMaterials.resolveRequest(
            1,
            with: .success(
                StudyMaterialSnapshot(
                    subjectID: 101,
                    meaningNote: nil,
                    readingNote: nil,
                    meaningSynonyms: ["Floor"],
                    updatedAt: Date(timeIntervalSince1970: 1)
                )
            )
        )
        await loadTask.value
        XCTAssertEqual(sut.currentSubject?.id, 101)
        XCTAssertEqual(sut.studyMaterial?.subjectID, 101)
        XCTAssertFalse(sut.isStudyNavigationInFlight)
        XCTAssertTrue(sut.canStudyNextSubject)

        let nextSubjectTask = Task { await sut.showNextStudySubject() }
        await controlledStudyMaterials.waitForRequest(2)
        let requestedSubjectIDs = await controlledStudyMaterials.requestedSubjectIDs()
        XCTAssertEqual(requestedSubjectIDs, [101, 102])
        XCTAssertEqual(sut.currentSubject?.id, 102)
        XCTAssertNil(sut.studyMaterial)
        XCTAssertTrue(sut.isStudyNavigationInFlight)
        await controlledStudyMaterials.resolveRequest(
            2,
            with: .success(
                StudyMaterialSnapshot(
                    subjectID: 102,
                    meaningNote: nil,
                    readingNote: nil,
                    meaningSynonyms: [],
                    updatedAt: Date(timeIntervalSince1970: 2)
                )
            )
        )
        await nextSubjectTask.value

        XCTAssertEqual(sut.currentSubject?.id, 102)
        XCTAssertEqual(sut.studyMaterial?.subjectID, 102)
        XCTAssertNil(sut.studyMaterialError)
        XCTAssertFalse(sut.isStudyNavigationInFlight)
        XCTAssertTrue(repository.attemptedLessonAssignmentIDs.isEmpty)
    }

    func test_submitCurrentAnswer_whenMeaningIsCorrect_holdsGradedPromptUntilContinue() async {
        repository.mockQueue = [
            LessonQueueItemSnapshot(
                assignmentID: 44,
                subject: SubjectSnapshot(
                    id: 102,
                    object: "vocabulary",
                    characters: "学校",
                    slug: "school",
                    level: 1,
                    meanings: [
                        MeaningSnapshot(meaning: "School", primary: true, acceptedAnswer: true),
                        MeaningSnapshot(
                            meaning: "Educational Institution",
                            primary: false,
                            acceptedAnswer: true
                        )
                    ],
                    readings: [ReadingSnapshot(reading: "がっこう", primary: true, acceptedAnswer: true)]
                )
            )
        ]

        await sut.load()
        await sut.startQuiz()
        sut.userAnswer = "Educational Institution"
        await sut.submitCurrentAnswer()

        XCTAssertEqual(sut.feedback, .correct)
        XCTAssertEqual(sut.questionLabel, "Meaning")
        XCTAssertEqual(sut.questionPlaceholder, "Type the meaning")
        XCTAssertEqual(sut.primaryQuizActionTitle, "Continue")
        XCTAssertTrue(sut.isAwaitingCorrectAdvance)
        XCTAssertFalse(sut.continuingStartsAssignment)
        XCTAssertEqual(sut.userAnswer, "Educational Institution")
        XCTAssertEqual(sut.state, .quizzing)
        XCTAssertTrue(repository.completedLessonAssignmentIDs.isEmpty)
        XCTAssertNil(repository.lessonSession?.draftAnswer)
        XCTAssertEqual(
            repository.lessonSession?.gradedCorrectAnswer?.submittedAnswer,
            "Educational Institution"
        )

        sut.userAnswer = "がっこう"
        await sut.submitCurrentAnswer()

        XCTAssertEqual(sut.feedback, .correct)
        XCTAssertEqual(sut.questionLabel, "Meaning")
        XCTAssertEqual(sut.primaryQuizActionTitle, "Continue")
        XCTAssertEqual(sut.state, .quizzing)
        XCTAssertTrue(repository.completedLessonAssignmentIDs.isEmpty)

        await sut.continueAfterCorrectAnswer()

        XCTAssertEqual(sut.feedback, .none)
        XCTAssertEqual(sut.questionLabel, "Reading")
        XCTAssertEqual(sut.questionPlaceholder, "Type the reading")
        XCTAssertEqual(sut.primaryQuizActionTitle, "Submit")
        XCTAssertFalse(sut.isAwaitingCorrectAdvance)
        XCTAssertEqual(sut.userAnswer, "")
        XCTAssertEqual(sut.state, .quizzing)
        XCTAssertTrue(repository.completedLessonAssignmentIDs.isEmpty)
    }

    func test_continueAfterIncorrectAnswer_requeuesSubjectBehindRemainingPair() async {
        repository.mockQueue = [
            LessonQueueItemSnapshot(
                assignmentID: 44,
                subject: SubjectSnapshot(
                    id: 102,
                    object: "kanji",
                    characters: "校",
                    slug: "school",
                    level: 1,
                    meanings: [MeaningSnapshot(meaning: "School", primary: true, acceptedAnswer: true)],
                    readings: [ReadingSnapshot(reading: "こう", primary: true, acceptedAnswer: true)]
                )
            ),
            makeLessonQueueItem(
                assignmentID: 45,
                subjectID: 103,
                object: "radical",
                level: 1,
                meaning: "Ground"
            )
        ]

        await sut.load()
        await sut.showNextStudySubject()
        await sut.startQuiz()
        sut.userAnswer = "academy"
        await sut.submitCurrentAnswer()

        XCTAssertTrue(sut.isAwaitingRetryAdvance)
        XCTAssertEqual(sut.currentSubject?.id, 102)
        XCTAssertEqual(sut.questionLabel, "Meaning")
        XCTAssertEqual(sut.userAnswer, "academy")
        XCTAssertNil(repository.lessonSession?.draftAnswer)
        XCTAssertEqual(
            repository.lessonSession?.gradedIncorrectAnswer,
            LessonGradedIncorrectAnswerSnapshot(
                assignmentID: 44,
                questionType: .meaning,
                submittedAnswer: "academy",
                expectedAnswer: "School"
            )
        )

        await sut.continueAfterIncorrectAnswer()

        XCTAssertFalse(sut.isAwaitingRetryAdvance)
        XCTAssertEqual(sut.currentSubject?.id, 103)
        XCTAssertEqual(sut.questionLabel, "Radical Name")
        XCTAssertEqual(sut.userAnswer, "")

        sut.userAnswer = "Ground"
        await sut.submitCurrentAnswer()
        await sut.continueAfterCorrectAnswer()

        XCTAssertEqual(sut.currentSubject?.id, 102)
        XCTAssertEqual(sut.questionLabel, "Meaning")
        XCTAssertEqual(repository.completedLessonAssignmentIDs, [45])
    }

    func test_load_afterIncorrectReading_restoresExactFeedbackAndContinueBoundary() async {
        repository.mockQueue = [
            LessonQueueItemSnapshot(
                assignmentID: 44,
                subject: SubjectSnapshot(
                    id: 102,
                    object: "kanji",
                    characters: "校",
                    slug: "school",
                    level: 1,
                    meanings: [MeaningSnapshot(meaning: "School", primary: true, acceptedAnswer: true)],
                    readings: [ReadingSnapshot(reading: "こう", primary: true, acceptedAnswer: true)]
                )
            )
        ]

        await sut.load()
        await sut.startQuiz()
        sut.userAnswer = "School"
        await sut.submitCurrentAnswer()
        await sut.continueAfterCorrectAnswer()
        sut.userAnswer = "がく"
        await sut.submitCurrentAnswer()

        let reconstructed = LessonSessionViewModel(
            repository: repository,
            studyMaterialRepository: studyMaterialRepository
        )
        await reconstructed.load()

        XCTAssertEqual(reconstructed.state, .quizzing)
        XCTAssertEqual(reconstructed.currentSubject?.id, 102)
        XCTAssertEqual(reconstructed.questionLabel, "Reading")
        XCTAssertEqual(reconstructed.feedback, .incorrect("こう"))
        XCTAssertEqual(reconstructed.userAnswer, "がく")
        XCTAssertEqual(reconstructed.primaryQuizActionTitle, "Continue")
        XCTAssertTrue(reconstructed.isAwaitingRetryAdvance)
        XCTAssertEqual(reconstructed.quizReferenceQuestionType, .reading)
        XCTAssertNil(repository.lessonSession?.draftAnswer)
        XCTAssertEqual(
            repository.lessonSession?.gradedIncorrectAnswer?.submittedAnswer,
            "がく"
        )
    }

    func test_load_whenIncorrectPayloadExpectedAnswerIsStale_dropsGradedStateSafely() async {
        repository.mockQueue = [
            makeLessonQueueItem(
                assignmentID: 43,
                subjectID: 101,
                object: "radical",
                level: 1,
                meaning: "Ground"
            )
        ]
        repository.lessonSession = LessonSessionSnapshot(
            remainingAssignmentIDs: [43],
            totalAssignmentCount: 1,
            phase: .quizzing,
            questionType: .meaning,
            quizPrompts: [
                LessonQuizPromptSnapshot(assignmentID: 43, questionType: .meaning)
            ],
            gradedIncorrectAnswer: LessonGradedIncorrectAnswerSnapshot(
                assignmentID: 43,
                questionType: .meaning,
                submittedAnswer: "Dirt",
                expectedAnswer: "Stale Ground"
            )
        )

        await sut.load()

        XCTAssertEqual(sut.state, .quizzing)
        XCTAssertEqual(sut.feedback, .none)
        XCTAssertEqual(sut.userAnswer, "")
        XCTAssertEqual(sut.primaryQuizActionTitle, "Submit")
        XCTAssertFalse(sut.isAwaitingRetryAdvance)
        XCTAssertNil(repository.lessonSession?.gradedIncorrectAnswer)
    }

    func test_load_whenCorrectAndIncorrectPayloadsCoexist_dropsAmbiguousGradeWithoutCompletion() async {
        repository.mockQueue = [
            makeLessonQueueItem(
                assignmentID: 43,
                subjectID: 101,
                object: "radical",
                level: 1,
                meaning: "Ground"
            )
        ]
        repository.lessonSession = LessonSessionSnapshot(
            remainingAssignmentIDs: [43],
            totalAssignmentCount: 1,
            phase: .quizzing,
            questionType: .meaning,
            quizPrompts: [
                LessonQuizPromptSnapshot(assignmentID: 43, questionType: .meaning)
            ],
            gradedCorrectAnswer: LessonGradedCorrectAnswerSnapshot(
                assignmentID: 43,
                questionType: .meaning,
                submittedAnswer: "Ground",
                requiresAssignmentCompletion: true
            ),
            gradedIncorrectAnswer: LessonGradedIncorrectAnswerSnapshot(
                assignmentID: 43,
                questionType: .meaning,
                submittedAnswer: "Dirt",
                expectedAnswer: "Ground"
            )
        )

        await sut.load()
        await sut.continueAfterCorrectAnswer()

        XCTAssertEqual(sut.state, .quizzing)
        XCTAssertEqual(sut.feedback, .none)
        XCTAssertEqual(sut.userAnswer, "")
        XCTAssertEqual(sut.primaryQuizActionTitle, "Submit")
        XCTAssertFalse(sut.isAwaitingCorrectAdvance)
        XCTAssertFalse(sut.isAwaitingRetryAdvance)
        XCTAssertNil(repository.lessonSession?.gradedCorrectAnswer)
        XCTAssertNil(repository.lessonSession?.gradedIncorrectAnswer)
        XCTAssertTrue(repository.attemptedLessonAssignmentIDs.isEmpty)
    }

    func test_load_whenIncorrectPayloadSubmittedAnswerIsNowAccepted_dropsGradedStateSafely() async {
        repository.mockQueue = [
            makeLessonQueueItem(
                assignmentID: 43,
                subjectID: 101,
                object: "radical",
                level: 1,
                meaning: "Ground"
            )
        ]
        repository.lessonSession = LessonSessionSnapshot(
            remainingAssignmentIDs: [43],
            totalAssignmentCount: 1,
            phase: .quizzing,
            questionType: .meaning,
            quizPrompts: [
                LessonQuizPromptSnapshot(assignmentID: 43, questionType: .meaning)
            ],
            gradedIncorrectAnswer: LessonGradedIncorrectAnswerSnapshot(
                assignmentID: 43,
                questionType: .meaning,
                submittedAnswer: "Ground",
                expectedAnswer: "Ground"
            )
        )

        await sut.load()

        XCTAssertEqual(sut.state, .quizzing)
        XCTAssertEqual(sut.feedback, .none)
        XCTAssertEqual(sut.userAnswer, "")
        XCTAssertEqual(sut.primaryQuizActionTitle, "Submit")
        XCTAssertFalse(sut.isAwaitingRetryAdvance)
        XCTAssertNil(repository.lessonSession?.gradedIncorrectAnswer)
    }

    func test_load_whenIncorrectMeaningBecameCachedUserSynonym_dropsGradedStateSafely() async {
        repository.mockQueue = [
            makeLessonQueueItem(
                assignmentID: 43,
                subjectID: 101,
                object: "radical",
                level: 1,
                meaning: "Ground"
            )
        ]
        repository.lessonSession = LessonSessionSnapshot(
            remainingAssignmentIDs: [43],
            totalAssignmentCount: 1,
            phase: .quizzing,
            questionType: .meaning,
            quizPrompts: [
                LessonQuizPromptSnapshot(assignmentID: 43, questionType: .meaning)
            ],
            gradedIncorrectAnswer: LessonGradedIncorrectAnswerSnapshot(
                assignmentID: 43,
                questionType: .meaning,
                submittedAnswer: "Floor",
                expectedAnswer: "Ground"
            )
        )
        studyMaterialRepository.materialsBySubjectID[101] = StudyMaterialSnapshot(
            subjectID: 101,
            meaningNote: nil,
            readingNote: nil,
            meaningSynonyms: ["Floor"],
            updatedAt: Date(timeIntervalSince1970: 1)
        )

        await sut.load()

        XCTAssertEqual(sut.feedback, .none)
        XCTAssertEqual(sut.userAnswer, "")
        XCTAssertFalse(sut.isAwaitingRetryAdvance)
        XCTAssertNil(repository.lessonSession?.gradedIncorrectAnswer)
    }

    func test_continueAfterIncorrectReading_requeuesOnlyReadingQuestion() async {
        repository.mockQueue = [
            LessonQueueItemSnapshot(
                assignmentID: 44,
                subject: SubjectSnapshot(
                    id: 102,
                    object: "kanji",
                    characters: "校",
                    slug: "school",
                    level: 1,
                    meanings: [MeaningSnapshot(meaning: "School", primary: true, acceptedAnswer: true)],
                    readings: [ReadingSnapshot(reading: "こう", primary: true, acceptedAnswer: true)]
                )
            ),
            makeLessonQueueItem(
                assignmentID: 45,
                subjectID: 103,
                object: "radical",
                level: 1,
                meaning: "Ground"
            )
        ]

        await sut.load()
        await sut.showNextStudySubject()
        await sut.startQuiz()
        sut.userAnswer = "School"
        await sut.submitCurrentAnswer()
        await sut.continueAfterCorrectAnswer()
        sut.userAnswer = "がく"
        await sut.submitCurrentAnswer()

        XCTAssertTrue(sut.isAwaitingRetryAdvance)
        XCTAssertEqual(sut.questionLabel, "Reading")

        await sut.continueAfterIncorrectAnswer()
        sut.userAnswer = "Ground"
        await sut.submitCurrentAnswer()
        await sut.continueAfterCorrectAnswer()

        XCTAssertEqual(sut.currentSubject?.id, 102)
        XCTAssertEqual(sut.questionLabel, "Reading")
        XCTAssertEqual(repository.completedLessonAssignmentIDs, [45])
    }

    func test_saveStudyMaterial_persistsAndPublishesSavedValues() async {
        repository.mockQueue = [
            LessonQueueItemSnapshot(
                assignmentID: 44,
                subject: SubjectSnapshot(
                    id: 102,
                    object: "kanji",
                    characters: "校",
                    slug: "school",
                    level: 1,
                    meanings: [MeaningSnapshot(meaning: "School", primary: true, acceptedAnswer: true)],
                    readings: [ReadingSnapshot(reading: "こう", primary: true, acceptedAnswer: true)]
                )
            )
        ]
        await sut.load()

        await sut.saveStudyMaterial(
            meaningNote: "Remember the campus.",
            readingNote: "School bell sound.",
            meaningSynonyms: ["Academy", "Campus"]
        )

        XCTAssertEqual(studyMaterialRepository.upsertedSubjectIDs, [102])
        XCTAssertEqual(sut.studyMaterial?.meaningNote, "Remember the campus.")
        XCTAssertEqual(sut.studyMaterial?.readingNote, "School bell sound.")
        XCTAssertEqual(sut.studyMaterial?.meaningSynonyms, ["Academy", "Campus"])
        XCTAssertNil(sut.studyMaterialError)
    }

    func test_addSynonymPreservesNotesAndIsAcceptedInLessonQuiz() async {
        repository.mockQueue = [
            makeLessonQueueItem(assignmentID: 44, subjectID: 102, object: "radical", level: 1, meaning: "Ground")
        ]
        studyMaterialRepository.materialsBySubjectID[102] = StudyMaterialSnapshot(
            subjectID: 102, meaningNote: "Picture the ground.", readingNote: nil,
            meaningSynonyms: ["Floor"], updatedAt: Date()
        )
        await sut.load()
        let saved = await sut.saveStudySynonym(.add(" Terrain "), subjectID: 102)

        XCTAssertTrue(saved)
        XCTAssertEqual(studyMaterialRepository.upsertedSubjectIDs, [102])
        XCTAssertEqual(sut.studyMaterial?.meaningNote, "Picture the ground.")
        XCTAssertEqual(sut.studyMaterial?.meaningSynonyms, ["Floor", "Terrain"])

        _ = await sut.startQuiz()
        sut.userAnswer = "Terrain"
        await sut.submitCurrentAnswer()
        XCTAssertEqual(sut.feedback, .correct)
    }

    func test_startQuizWaitsForInlineSynonymSaveAndGradesConfirmedAnswer() async {
        repository.mockQueue = [
            makeLessonQueueItem(assignmentID: 44, subjectID: 102, object: "radical", level: 1, meaning: "Ground")
        ]
        studyMaterialRepository.materialsBySubjectID[102] = StudyMaterialSnapshot(
            subjectID: 102, meaningNote: "Cached ground note", readingNote: nil,
            meaningSynonyms: ["Floor"], updatedAt: Date()
        )
        await sut.load()
        studyMaterialRepository.materialOnSync = StudyMaterialSnapshot(
            subjectID: 102, meaningNote: "Website ground note", readingNote: nil,
            meaningSynonyms: ["Floor", "Soil"], updatedAt: Date()
        )
        let writeStarted = expectation(description: "synonym write started")
        let continuation = AsyncStream<Void>.makeStream()
        studyMaterialRepository.beforeUpsert = {
            writeStarted.fulfill()
            for await _ in continuation.stream { break }
        }
        let save = Task { await sut.saveStudySynonym(.add("Terrain"), subjectID: 102) }
        await fulfillment(of: [writeStarted], timeout: 5)

        let pendingTransition = await sut.startQuiz()
        XCTAssertEqual(pendingTransition, .unavailable)
        XCTAssertEqual(sut.state, .studying)
        continuation.continuation.finish()
        let saved = await save.value
        XCTAssertTrue(saved)
        XCTAssertEqual(sut.studyMaterial?.meaningNote, "Website ground note")
        XCTAssertEqual(sut.studyMaterial?.meaningSynonyms, ["Floor", "Soil", "Terrain"])

        let transition = await sut.startQuiz()
        XCTAssertEqual(transition, .beganQuiz)
        sut.userAnswer = "Terrain"
        await sut.submitCurrentAnswer()
        XCTAssertEqual(sut.feedback, .correct)
    }

    func test_startQuiz_beforeLastStudySubject_keepsStudying() async {
        repository.mockQueue = [
            LessonQueueItemSnapshot(
                assignmentID: 40,
                subject: SubjectSnapshot(
                    id: 98,
                    object: "radical",
                    characters: "一",
                    slug: "ground",
                    level: 1,
                    meanings: [MeaningSnapshot(meaning: "Ground", primary: true, acceptedAnswer: true)],
                    readings: []
                )
            ),
            LessonQueueItemSnapshot(
                assignmentID: 41,
                subject: SubjectSnapshot(
                    id: 99,
                    object: "radical",
                    characters: "二",
                    slug: "two",
                    level: 1,
                    meanings: [MeaningSnapshot(meaning: "Two", primary: true, acceptedAnswer: true)],
                    readings: []
                )
            )
        ]

        await sut.load()
        let transition = await sut.startQuiz()

        XCTAssertEqual(transition, .unavailable)
        XCTAssertEqual(sut.state, .studying)
        XCTAssertEqual(sut.currentSubject?.id, 98)
        XCTAssertEqual(sut.progressText, "1/2")
    }

    func test_quizFlow_whenAnswersCorrect_completesSession() async {
        repository.mockQueue = [
            LessonQueueItemSnapshot(
                assignmentID: 42,
                subject: SubjectSnapshot(
                    id: 100,
                    object: "kanji",
                    characters: "部",
                    slug: "part",
                    level: 1,
                    meanings: [MeaningSnapshot(meaning: "Part", primary: true, acceptedAnswer: true)],
                    readings: [ReadingSnapshot(reading: "ぶ", primary: true, acceptedAnswer: true)]
                )
            )
        ]

        await sut.load()
        XCTAssertEqual(sut.state, .studying)

        let transition = await sut.startQuiz()
        XCTAssertEqual(transition, .beganQuiz)
        XCTAssertEqual(sut.state, .quizzing)
        XCTAssertEqual(sut.quizProgressText, "Subject 1/1 • Meaning 1/2")
        XCTAssertEqual(sut.quizQuestionProgressText, "1/2")
        XCTAssertEqual(sut.questionPlaceholder, "Type the meaning")

        sut.userAnswer = "Part"
        await sut.submitCurrentAnswer()
        XCTAssertEqual(sut.questionLabel, "Meaning")
        XCTAssertEqual(sut.quizProgressText, "Subject 1/1 • Meaning 1/2")

        await sut.continueAfterCorrectAnswer()
        XCTAssertEqual(sut.questionLabel, "Reading")
        XCTAssertEqual(sut.quizProgressText, "Subject 1/1 • Reading 2/2")
        XCTAssertEqual(sut.quizQuestionProgressText, "2/2")
        XCTAssertEqual(sut.questionPlaceholder, "Type the reading")

        sut.userAnswer = "ぶ"
        await sut.submitCurrentAnswer()

        XCTAssertEqual(sut.feedback, .correct)
        XCTAssertEqual(sut.state, .quizzing)
        XCTAssertEqual(sut.questionLabel, "Reading")

        await sut.continueAfterCorrectAnswer()

        XCTAssertEqual(sut.state, .complete)
        XCTAssertEqual(sut.progressText, "1/1")
        XCTAssertEqual(repository.completedLessonAssignmentIDs, [42])
    }

    func test_submitCurrentAnswer_afterFeedback_exposesOnlyAnsweredQuestionDetails() async {
        repository.mockQueue = [
            LessonQueueItemSnapshot(
                assignmentID: 42,
                subject: SubjectSnapshot(
                    id: 100,
                    object: "kanji",
                    characters: "校",
                    slug: "school",
                    level: 1,
                    meanings: [MeaningSnapshot(meaning: "School", primary: true, acceptedAnswer: true)],
                    readings: [ReadingSnapshot(reading: "こう", primary: true, acceptedAnswer: true)],
                    meaningMnemonic: "A school beside a tree.",
                    readingMnemonic: "Hear the school bell say こう."
                )
            )
        ]

        await sut.load()
        XCTAssertTrue(sut.subjectPresentation?.accessibilityLabel.contains("School") == true)
        await sut.startQuiz()
        XCTAssertEqual(sut.subjectPresentation?.identity, .characters("校"))
        XCTAssertEqual(sut.subjectPresentation?.headerTitle, "校")
        XCTAssertEqual(sut.subjectPresentation?.accessibilityLabel.contains("School"), false)
        XCTAssertFalse(sut.canShowQuizReference)
        sut.userAnswer = "academy"
        await sut.submitCurrentAnswer()

        XCTAssertTrue(sut.canShowQuizReference)
        XCTAssertEqual(sut.quizReferenceQuestionType, .meaning)

        await sut.continueAfterIncorrectAnswer()
        XCTAssertEqual(sut.subjectPresentation?.accessibilityLabel.contains("School"), false)
        XCTAssertFalse(sut.canShowQuizReference)
        sut.userAnswer = "school"
        await sut.submitCurrentAnswer()

        XCTAssertEqual(sut.questionLabel, "Meaning")
        XCTAssertTrue(sut.canShowQuizReference)
        XCTAssertEqual(
            sut.quizReferenceQuestionType,
            .meaning,
            "Correct meaning feedback must not reveal the unanswered reading side."
        )

        await sut.continueAfterCorrectAnswer()

        XCTAssertEqual(sut.questionLabel, "Reading")
        XCTAssertFalse(sut.canShowQuizReference)
        XCTAssertEqual(sut.subjectPresentation?.accessibilityLabel.contains("School"), false)
        XCTAssertEqual(sut.subjectPresentation?.accessibilityLabel.contains("こう"), false)
    }

    func test_submitCurrentAnswer_whenAssignmentStartFails_keepsQuizRetryable() async {
        repository.mockQueue = [
            LessonQueueItemSnapshot(
                assignmentID: 43,
                subject: SubjectSnapshot(
                    id: 101,
                    object: "radical",
                    characters: "一",
                    slug: "ground",
                    level: 1,
                    meanings: [MeaningSnapshot(meaning: "Ground", primary: true, acceptedAnswer: true)],
                    readings: []
                )
            )
        ]
        repository.completeLessonError = NSError(
            domain: "LessonSessionViewModelTests",
            code: 1,
            userInfo: [NSLocalizedDescriptionKey: "Could not start assignment"]
        )

        await sut.load()
        await sut.startQuiz()
        sut.userAnswer = "Ground"
        await sut.submitCurrentAnswer()
        await sut.continueAfterCorrectAnswer()

        XCTAssertEqual(sut.state, .quizzing)
        XCTAssertEqual(
            sut.feedback,
            .submissionFailed("Could not start assignment")
        )
        XCTAssertEqual(sut.currentSubject?.id, 101)
        XCTAssertEqual(sut.userAnswer, "Ground")
        XCTAssertTrue(repository.completedLessonAssignmentIDs.isEmpty)
        XCTAssertEqual(repository.attemptedLessonAssignmentIDs, [43])
    }

    func test_retryPendingCompletion_afterAmbiguousFailure_confirmsStartedWithoutRepeatingMutation() async {
        repository.mockQueue = [
            LessonQueueItemSnapshot(
                assignmentID: 43,
                subject: SubjectSnapshot(
                    id: 101,
                    object: "radical",
                    characters: "一",
                    slug: "ground",
                    level: 1,
                    meanings: [MeaningSnapshot(meaning: "Ground", primary: true, acceptedAnswer: true)],
                    readings: []
                )
            )
        ]
        repository.completeLessonFailuresRemaining = 1
        repository.completeLessonError = NSError(
            domain: "LessonSessionViewModelTests",
            code: -1009,
            userInfo: [NSLocalizedDescriptionKey: "The Internet connection appears to be offline."]
        )

        await sut.load()
        await sut.startQuiz()
        sut.userAnswer = "Ground"
        await sut.submitCurrentAnswer()
        await sut.continueAfterCorrectAnswer()

        XCTAssertEqual(sut.primaryQuizActionTitle, "Check Status")
        XCTAssertEqual(sut.state, .quizzing)
        XCTAssertFalse(sut.canSubmitCurrentAnswer)
        XCTAssertTrue(sut.canPerformPrimaryQuizAction)
        XCTAssertEqual(repository.attemptedLessonAssignmentIDs, [43])
        XCTAssertTrue(repository.completedLessonAssignmentIDs.isEmpty)

        repository.lessonCompletionReconciliation = .confirmedStarted
        await sut.retryPendingCompletion()

        XCTAssertEqual(sut.state, .complete)
        XCTAssertEqual(repository.attemptedLessonAssignmentIDs, [43])
        XCTAssertEqual(repository.reconciledLessonAssignmentIDs, [43])
        XCTAssertTrue(repository.completedLessonAssignmentIDs.isEmpty)
    }

    func test_retryPendingCompletion_whenStatusConfirmsNotStarted_enablesExplicitRetryAndClearsNextAnswer() async {
        repository.mockQueue = [
            makeLessonQueueItem(
                assignmentID: 43,
                subjectID: 101,
                object: "radical",
                level: 1,
                meaning: "Ground"
            ),
            makeLessonQueueItem(
                assignmentID: 44,
                subjectID: 102,
                object: "radical",
                level: 1,
                meaning: "School"
            )
        ]
        repository.completeLessonFailuresRemaining = 1
        repository.completeLessonError = NSError(
            domain: "LessonSessionViewModelTests",
            code: -1009,
            userInfo: [NSLocalizedDescriptionKey: "The Internet connection appears to be offline."]
        )

        await sut.load()
        await sut.showNextStudySubject()
        await sut.startQuiz()
        sut.userAnswer = "Ground"
        await sut.submitCurrentAnswer()
        await sut.continueAfterCorrectAnswer()

        XCTAssertEqual(sut.primaryQuizActionTitle, "Check Status")
        XCTAssertEqual(sut.userAnswer, "Ground")

        await sut.retryPendingCompletion()

        XCTAssertEqual(sut.state, .quizzing)
        XCTAssertEqual(sut.primaryQuizActionTitle, "Retry Save")
        XCTAssertEqual(
            sut.feedback,
            .submissionFailed("WaniKani confirmed this lesson was not started.")
        )
        XCTAssertEqual(repository.attemptedLessonAssignmentIDs, [43])
        XCTAssertEqual(repository.reconciledLessonAssignmentIDs, [43])

        repository.completeLessonError = nil
        await sut.retryPendingCompletion()

        XCTAssertEqual(sut.state, .quizzing)
        XCTAssertEqual(sut.currentSubject?.id, 102)
        XCTAssertEqual(sut.questionLabel, "Radical Name")
        XCTAssertEqual(sut.userAnswer, "")
        XCTAssertNil(repository.lessonSession?.draftAnswer)
        XCTAssertNil(repository.lessonSession?.pendingCompletionAssignmentID)
        XCTAssertEqual(repository.attemptedLessonAssignmentIDs, [43, 43])
        XCTAssertEqual(repository.completedLessonAssignmentIDs, [43])
    }

    func test_retryPendingCompletion_whenStatusConfirmsNotStarted_reusesExactCompletionEnvelope() async {
        let originalStartedAt = Date(timeIntervalSince1970: 1_725_000_123)
        repository.mockQueue = [
            makeLessonQueueItem(
                assignmentID: 43,
                subjectID: 101,
                object: "radical",
                level: 1,
                meaning: "Ground"
            )
        ]
        repository.completeLessonFailuresRemaining = 1
        sut = LessonSessionViewModel(
            repository: repository,
            studyMaterialRepository: studyMaterialRepository,
            now: { originalStartedAt }
        )

        await sut.load()
        await sut.startQuiz()
        sut.userAnswer = "Ground"
        await sut.submitCurrentAnswer()
        await sut.continueAfterCorrectAnswer()

        XCTAssertEqual(repository.lessonSession?.pendingCompletionAssignmentID, 43)
        XCTAssertEqual(repository.lessonSession?.draftAnswer, "Ground")
        XCTAssertEqual(repository.lessonSession?.pendingCompletionStartedAt, originalStartedAt)
        XCTAssertEqual(repository.attemptedLessonStartedAts, [originalStartedAt])

        await sut.retryPendingCompletion()

        XCTAssertEqual(repository.lessonSession?.pendingCompletionAssignmentID, 43)
        XCTAssertEqual(repository.lessonSession?.draftAnswer, "Ground")
        XCTAssertEqual(repository.lessonSession?.pendingCompletionStartedAt, originalStartedAt)

        await sut.retryPendingCompletion()

        XCTAssertEqual(repository.attemptedLessonAssignmentIDs, [43, 43])
        XCTAssertEqual(repository.attemptedLessonStartedAts, [originalStartedAt, originalStartedAt])
    }

    func test_retryPendingCompletion_afterRelaunch_reusesPersistedCompletionTimestamp() async {
        let originalStartedAt = Date(timeIntervalSince1970: 1_725_000_123)
        let replacementClockValue = Date(timeIntervalSince1970: 1_799_999_999)
        repository.mockQueue = [
            makeLessonQueueItem(
                assignmentID: 43,
                subjectID: 101,
                object: "radical",
                level: 1,
                meaning: "Ground"
            )
        ]
        repository.completeLessonFailuresRemaining = 1
        sut = LessonSessionViewModel(
            repository: repository,
            studyMaterialRepository: studyMaterialRepository,
            now: { originalStartedAt }
        )

        await sut.load()
        await sut.startQuiz()
        sut.userAnswer = "Ground"
        await sut.submitCurrentAnswer()
        await sut.continueAfterCorrectAnswer()

        let resumed = LessonSessionViewModel(
            repository: repository,
            studyMaterialRepository: studyMaterialRepository,
            now: { replacementClockValue }
        )
        await resumed.load()
        await resumed.retryPendingCompletion()
        await resumed.retryPendingCompletion()

        XCTAssertEqual(repository.attemptedLessonStartedAts, [originalStartedAt, originalStartedAt])
        XCTAssertNotEqual(repository.attemptedLessonStartedAts.last, replacementClockValue)
    }

    func test_retryPendingCompletion_whenLegacyIntentHasNoTimestamp_createsAndUsesOneSafeRetryTimestamp() async {
        let retryStartedAt = Date(timeIntervalSince1970: 1_725_000_456)
        repository.mockQueue = [
            makeLessonQueueItem(
                assignmentID: 43,
                subjectID: 101,
                object: "radical",
                level: 1,
                meaning: "Ground"
            )
        ]
        repository.lessonSession = LessonSessionSnapshot(
            remainingAssignmentIDs: [43],
            totalAssignmentCount: 1,
            phase: .quizzing,
            questionType: .meaning,
            quizPrompts: [
                LessonQuizPromptSnapshot(assignmentID: 43, questionType: .meaning)
            ],
            draftAnswer: "Ground",
            pendingCompletionAssignmentID: 43,
            pendingCompletionStartedAt: nil,
            completionIntentState: .unknown,
            submissionErrorMessage: "The response was lost."
        )
        sut = LessonSessionViewModel(
            repository: repository,
            studyMaterialRepository: studyMaterialRepository,
            now: { retryStartedAt }
        )

        await sut.load()
        await sut.retryPendingCompletion()

        XCTAssertEqual(sut.primaryQuizActionTitle, "Retry Save")
        XCTAssertNil(repository.lessonSession?.pendingCompletionStartedAt)
        XCTAssertTrue(repository.attemptedLessonStartedAts.isEmpty)

        await sut.retryPendingCompletion()

        XCTAssertEqual(repository.attemptedLessonStartedAts, [retryStartedAt])
        XCTAssertEqual(sut.state, .complete)
    }

    func test_retryPendingCompletion_whenStatusCheckFails_staysUnknownWithoutRepeatingMutation() async {
        repository.mockQueue = [
            makeLessonQueueItem(
                assignmentID: 43,
                subjectID: 101,
                object: "radical",
                level: 1,
                meaning: "Ground"
            )
        ]
        repository.completeLessonFailuresRemaining = 1
        repository.completeLessonError = NSError(
            domain: "LessonSessionViewModelTests",
            code: -1005,
            userInfo: [NSLocalizedDescriptionKey: "The connection was lost."]
        )

        await sut.load()
        await sut.startQuiz()
        sut.userAnswer = "Ground"
        await sut.submitCurrentAnswer()
        await sut.continueAfterCorrectAnswer()

        repository.lessonCompletionReconciliationError = NSError(
            domain: "LessonSessionViewModelTests",
            code: 500,
            userInfo: [NSLocalizedDescriptionKey: "Status is unavailable."]
        )
        await sut.retryPendingCompletion()

        XCTAssertEqual(sut.state, .quizzing)
        XCTAssertEqual(sut.primaryQuizActionTitle, "Check Status")
        XCTAssertEqual(repository.attemptedLessonAssignmentIDs, [43])
        XCTAssertEqual(repository.reconciledLessonAssignmentIDs, [43])
        XCTAssertEqual(repository.lessonSession?.completionIntentState, .unknown)
        XCTAssertEqual(sut.feedback, .submissionFailed("Status is unavailable."))
    }

    func test_retryPendingCompletion_whenStatusCheckActivatedConcurrently_issuesOneInFlightRequest() async {
        let queueItem = makeLessonQueueItem(
            assignmentID: 43,
            subjectID: 101,
            object: "radical",
            level: 1,
            meaning: "Ground"
        )
        let controlledRepository = ControlledLessonCompletionRepository(
            queue: [queueItem],
            session: LessonSessionSnapshot(
                remainingAssignmentIDs: [43],
                totalAssignmentCount: 1,
                phase: .quizzing,
                questionType: .meaning,
                quizPrompts: [
                    LessonQuizPromptSnapshot(assignmentID: 43, questionType: .meaning)
                ],
                draftAnswer: "Ground",
                pendingCompletionAssignmentID: 43,
                submissionErrorMessage: "No internet connection."
            )
        )
        let controlledSUT = LessonSessionViewModel(
            repository: controlledRepository,
            studyMaterialRepository: studyMaterialRepository
        )
        await controlledSUT.load()

        let firstRetry = Task { await controlledSUT.retryPendingCompletion() }
        await controlledRepository.waitForReconciliationAttempt()
        XCTAssertEqual(controlledSUT.submissionActivity, .checkingStatus)
        XCTAssertEqual(controlledSUT.primaryQuizProgressTitle, "Checking...")
        let duplicateRetry = Task { await controlledSUT.retryPendingCompletion() }
        await Task.yield()

        let attemptsWhileSuspended = await controlledRepository.reconciliationAttemptCount()
        XCTAssertEqual(attemptsWhileSuspended, 1)

        await controlledRepository.finishReconciliationRequests(result: .confirmedStarted)
        await firstRetry.value
        await duplicateRetry.value

        XCTAssertEqual(controlledSUT.state, .complete)
        let finalAttemptCount = await controlledRepository.reconciliationAttemptCount()
        XCTAssertEqual(finalAttemptCount, 1)
        let completionAttemptCount = await controlledRepository.completionAttemptCount()
        XCTAssertEqual(completionAttemptCount, 0)
    }

    func test_assignmentStart_whileRequestIsInFlight_persistsUnknownIntentForRelaunch() async {
        let queueItem = makeLessonQueueItem(
            assignmentID: 43,
            subjectID: 101,
            object: "radical",
            level: 1,
            meaning: "Ground"
        )
        let controlledRepository = ControlledLessonCompletionRepository(
            queue: [queueItem],
            session: nil
        )
        let controlledSUT = LessonSessionViewModel(
            repository: controlledRepository,
            studyMaterialRepository: studyMaterialRepository
        )
        await controlledSUT.load()
        await controlledSUT.showNextStudySubject()
        await controlledSUT.startQuiz()
        controlledSUT.userAnswer = "Ground"
        await controlledSUT.submitCurrentAnswer()

        let continueTask = Task { await controlledSUT.continueAfterCorrectAnswer() }
        await controlledRepository.waitForCompletionAttempt()

        XCTAssertEqual(controlledSUT.submissionActivity, .saving)
        XCTAssertEqual(controlledSUT.primaryQuizProgressTitle, "Saving...")

        let inFlightSnapshot = await controlledRepository.fetchLessonSession()
        XCTAssertEqual(inFlightSnapshot?.pendingCompletionAssignmentID, 43)
        XCTAssertEqual(inFlightSnapshot?.completionIntentState, .unknown)

        let resumed = LessonSessionViewModel(
            repository: controlledRepository,
            studyMaterialRepository: studyMaterialRepository
        )
        await resumed.load()
        XCTAssertEqual(resumed.primaryQuizActionTitle, "Check Status")

        let statusTask = Task { await resumed.retryPendingCompletion() }
        await controlledRepository.waitForReconciliationAttempt()
        let completionAttemptsBeforeRelease = await controlledRepository.completionAttemptCount()
        let reconciliationAttemptsBeforeRelease = await controlledRepository.reconciliationAttemptCount()
        XCTAssertEqual(completionAttemptsBeforeRelease, 1)
        XCTAssertEqual(reconciliationAttemptsBeforeRelease, 1)

        await controlledRepository.finishCompletionRequests()
        await continueTask.value
        await statusTask.value
        XCTAssertEqual(controlledSUT.state, .complete)
        XCTAssertEqual(resumed.state, .complete)
        let finalCompletionAttempts = await controlledRepository.completionAttemptCount()
        XCTAssertEqual(finalCompletionAttempts, 1)
    }

    func test_load_whenCalledConcurrently_fetchesQueueOnce() async {
        repository.mockQueue = [
            LessonQueueItemSnapshot(
                assignmentID: 44,
                subject: SubjectSnapshot(
                    id: 102,
                    object: "kanji",
                    characters: "校",
                    slug: "school",
                    level: 1,
                    meanings: [MeaningSnapshot(meaning: "School", primary: true, acceptedAnswer: true)],
                    readings: [ReadingSnapshot(reading: "こう", primary: true, acceptedAnswer: true)]
                )
            )
        ]
        repository.fetchLessonQueueDelayNanoseconds = 50_000_000

        async let firstLoad: Void = sut.load()
        async let secondLoad: Void = sut.load()
        _ = await (firstLoad, secondLoad)

        XCTAssertEqual(repository.fetchLessonQueueCallCount, 1)
        XCTAssertEqual(sut.state, .studying)
    }

    func test_queueFailurePresentation_preservesOfflineServerAndValidRateLimitMeaning() {
        let now = Date(timeIntervalSince1970: 2_000)

        let offline = LessonSessionViewModel.QueueFailurePresentation(
            error: NetworkError.noConnection,
            now: now
        )
        let server = LessonSessionViewModel.QueueFailurePresentation(
            error: NetworkError.serverError(statusCode: 503),
            now: now
        )
        let rateLimited = LessonSessionViewModel.QueueFailurePresentation(
            error: NetworkError.rateLimited(retryAfter: 3),
            now: now
        )

        XCTAssertEqual(offline.kind, .offline)
        XCTAssertTrue(offline.allowsRetry(at: now))
        XCTAssertEqual(server.kind, .server(statusCode: 503))
        XCTAssertTrue(server.message.contains("503"))
        XCTAssertEqual(rateLimited.kind, .rateLimited)
        XCTAssertEqual(rateLimited.retryNotBefore, now.addingTimeInterval(3))
        XCTAssertEqual(rateLimited.remainingSeconds(at: now), 3)
        XCTAssertFalse(rateLimited.allowsRetry(at: now.addingTimeInterval(2.999)))
        XCTAssertTrue(rateLimited.allowsRetry(at: now.addingTimeInterval(3)))
    }

    func test_queueFailurePresentation_zeroAndNegativeRateLimitAllowImmediateRetry() {
        let now = Date(timeIntervalSince1970: 2_000)

        for retryAfter in [0, -1] {
            let presentation = LessonSessionViewModel.QueueFailurePresentation(
                error: NetworkError.rateLimited(retryAfter: retryAfter),
                now: now
            )

            XCTAssertEqual(presentation.kind, .rateLimited)
            XCTAssertNil(presentation.retryNotBefore)
            XCTAssertNil(presentation.remainingSeconds(at: now))
            XCTAssertTrue(presentation.allowsRetry(at: now))
            XCTAssertEqual(presentation.retryTitle(at: now), "Retry")
        }
    }

    func test_queueFailurePresentation_oversizedRateLimitNeverBuildsCountdownOrAllowsRetry() {
        let now = Date(timeIntervalSince1970: 2_000)
        let presentation = LessonSessionViewModel.QueueFailurePresentation(
            error: NetworkError.rateLimited(retryAfter: Int.max),
            now: now
        )

        XCTAssertEqual(presentation.kind, .malformedRateLimit)
        XCTAssertNil(presentation.retryNotBefore)
        XCTAssertNil(presentation.remainingSeconds(at: now))
        XCTAssertFalse(presentation.allowsRetry(at: now))
        XCTAssertEqual(presentation.retryTitle(at: now), "Retry unavailable")
    }

    func test_retryQueueLoad_zeroAndNegativeRateLimitRecoverImmediately() async {
        let now = Date(timeIntervalSince1970: 2_000)
        let queueItem = makeLessonQueueItem(
            assignmentID: 44,
            subjectID: 102,
            object: "kanji",
            level: 1,
            meaning: "School"
        )

        for retryAfter in [0, -1] {
            repository = MockLessonSessionRepository()
            repository.mockQueue = [queueItem]
            repository.error = NetworkError.rateLimited(retryAfter: retryAfter)
            sut = LessonSessionViewModel(
                repository: repository,
                studyMaterialRepository: studyMaterialRepository,
                now: { now }
            )

            await sut.load()
            XCTAssertEqual(sut.queueFailure?.kind, .rateLimited)
            XCTAssertTrue(sut.queueFailure?.allowsRetry(at: now) ?? false)

            repository.error = nil
            await sut.retryQueueLoad(at: now)

            XCTAssertEqual(sut.state, .studying)
            XCTAssertEqual(sut.currentSubject?.id, queueItem.subject.id)
            XCTAssertNil(sut.queueFailure)
        }
    }

    func test_retryQueueLoad_validRateLimitWaitsUntilExactDeadlineThenRecoversSameQueueOnce() async {
        let now = Date(timeIntervalSince1970: 2_000)
        let queueItem = makeLessonQueueItem(
            assignmentID: 44,
            subjectID: 102,
            object: "kanji",
            level: 1,
            meaning: "School"
        )
        repository.mockQueue = [queueItem]
        repository.error = NetworkError.rateLimited(retryAfter: 3)
        sut = LessonSessionViewModel(
            repository: repository,
            studyMaterialRepository: studyMaterialRepository,
            now: { now }
        )

        await sut.load()
        XCTAssertEqual(sut.queueFailure?.kind, .rateLimited)

        repository.error = nil
        await sut.retryQueueLoad(at: now.addingTimeInterval(2.999))
        XCTAssertEqual(sut.queueFailure?.kind, .rateLimited)
        XCTAssertNil(sut.currentSubject)

        await sut.retryQueueLoad(at: now.addingTimeInterval(3))
        XCTAssertEqual(sut.state, .studying)
        XCTAssertEqual(sut.currentSubject?.id, queueItem.subject.id)
        XCTAssertNil(sut.queueFailure)
    }

    func test_retryQueueLoad_repeatedRateLimitOwnsOneNewDeadlinePerFailedAttempt() async {
        let clock = LessonQueueTestClock(now: Date(timeIntervalSince1970: 2_000))
        repository.error = NetworkError.rateLimited(retryAfter: 3)
        sut = LessonSessionViewModel(
            repository: repository,
            studyMaterialRepository: studyMaterialRepository,
            now: clock.read
        )

        await sut.load()
        XCTAssertEqual(
            sut.queueFailure?.retryNotBefore,
            Date(timeIntervalSince1970: 2_003)
        )

        clock.set(Date(timeIntervalSince1970: 2_003))
        await sut.retryQueueLoad()

        XCTAssertEqual(sut.queueFailure?.kind, .rateLimited)
        XCTAssertEqual(
            sut.queueFailure?.retryNotBefore,
            Date(timeIntervalSince1970: 2_006)
        )
        XCTAssertFalse(sut.queueFailure?.allowsRetry(at: clock.read()) ?? true)
    }

    func test_cancelQueueLoad_staleCompletionCannotReplaceNewGeneration() async {
        let staleItem = makeLessonQueueItem(
            assignmentID: 40,
            subjectID: 100,
            object: "radical",
            level: 1,
            meaning: "Stale"
        )
        let currentItem = makeLessonQueueItem(
            assignmentID: 41,
            subjectID: 101,
            object: "radical",
            level: 1,
            meaning: "Current"
        )
        let controlledRepository = StaleLessonQueueRepository(
            firstQueue: [staleItem],
            secondQueue: [currentItem]
        )
        let viewModel = LessonSessionViewModel(
            repository: controlledRepository,
            studyMaterialRepository: studyMaterialRepository
        )

        let staleLoad = Task { await viewModel.load() }
        await controlledRepository.waitForFirstRequest()
        viewModel.cancelQueueLoad()

        await viewModel.load()
        XCTAssertEqual(viewModel.currentSubject?.id, currentItem.subject.id)

        await controlledRepository.resolveFirstRequest()
        await staleLoad.value

        XCTAssertEqual(viewModel.state, .studying)
        XCTAssertEqual(viewModel.currentSubject?.id, currentItem.subject.id)
    }

    func test_pronunciationAudioURL_withInjectedSelectionSeed_isStableAcrossSessions() async throws {
        repository.studySettings = StudySettingsSnapshot(
            pronunciationVoicePreference: .random,
            lessonAudioAutoplay: false,
            reviewAudioAutoplay: false,
            extraStudyAudioAutoplay: false,
            lessonBatchSize: 5,
            undoButtonEnabled: true,
            lastSyncDate: nil
        )
        repository.mockQueue = [
            LessonQueueItemSnapshot(
                assignmentID: 45,
                subject: SubjectSnapshot(
                    id: 200,
                    object: "vocabulary",
                    characters: "学校",
                    slug: "school",
                    level: 1,
                    meanings: [MeaningSnapshot(meaning: "School", primary: true, acceptedAnswer: true)],
                    readings: [ReadingSnapshot(reading: "がっこう", primary: true, acceptedAnswer: true)],
                    pronunciationAudios: [
                        makePronunciationAudio(
                            name: "Kenichi",
                            gender: "male",
                            actorID: 1,
                            sourceID: 11,
                            url: "file:///tmp/lesson-kenichi.wav"
                        ),
                        makePronunciationAudio(
                            name: "Kyoko",
                            gender: "female",
                            actorID: 2,
                            sourceID: 12,
                            url: "file:///tmp/lesson-kyoko.wav"
                        )
                    ]
                )
            )
        ]

        let firstSession = LessonSessionViewModel(
            repository: repository,
            studyMaterialRepository: studyMaterialRepository,
            pronunciationSelectionSeed: 1,
            pronunciationAssetPolicy: .hermeticFixture
        )
        await firstSession.load()

        let secondSession = LessonSessionViewModel(
            repository: repository,
            studyMaterialRepository: studyMaterialRepository,
            pronunciationSelectionSeed: 1,
            pronunciationAssetPolicy: .hermeticFixture
        )
        await secondSession.load()

        let expectedURL = "file:///tmp/lesson-kyoko.wav"
        XCTAssertEqual(try XCTUnwrap(firstSession.pronunciationAudioURL).absoluteString, expectedURL)
        XCTAssertEqual(try XCTUnwrap(secondSession.pronunciationAudioURL).absoluteString, expectedURL)
    }

    func test_load_afterCorrectPairedPrompt_restoresGradedMeaningUntilContinue() async {
        repository.mockQueue = [
            LessonQueueItemSnapshot(
                assignmentID: 45,
                subject: SubjectSnapshot(
                    id: 103,
                    object: "kanji",
                    characters: "校",
                    slug: "school",
                    level: 1,
                    meanings: [MeaningSnapshot(meaning: "School", primary: true, acceptedAnswer: true)],
                    readings: [ReadingSnapshot(reading: "こう", primary: true, acceptedAnswer: true)]
                )
            )
        ]

        await sut.load()
        await sut.startQuiz()
        sut.userAnswer = "School"
        await sut.submitCurrentAnswer()

        let resumed = LessonSessionViewModel(
            repository: repository,
            studyMaterialRepository: studyMaterialRepository
        )
        await resumed.load()

        XCTAssertEqual(resumed.state, .quizzing)
        XCTAssertEqual(resumed.currentSubject?.id, 103)
        XCTAssertEqual(resumed.questionLabel, "Meaning")
        XCTAssertEqual(resumed.feedback, .correct)
        XCTAssertEqual(resumed.primaryQuizActionTitle, "Continue")
        XCTAssertTrue(resumed.isAwaitingCorrectAdvance)
        XCTAssertEqual(resumed.userAnswer, "School")
        XCTAssertTrue(repository.attemptedLessonAssignmentIDs.isEmpty)

        await resumed.continueAfterCorrectAnswer()

        XCTAssertEqual(resumed.questionLabel, "Reading")
        XCTAssertEqual(resumed.feedback, .none)
        XCTAssertFalse(resumed.isAwaitingCorrectAdvance)
        XCTAssertTrue(repository.attemptedLessonAssignmentIDs.isEmpty)
    }

    func test_load_whenSavedAssignmentDisappears_restoresSurvivingPromptWithoutNewLessons() async {
        repository.mockQueue = [
            makeLessonQueueItem(
                assignmentID: 44,
                subjectID: 102,
                object: "kanji",
                level: 1,
                meaning: "School",
                readings: [
                    ReadingSnapshot(
                        reading: "こう",
                        primary: true,
                        acceptedAnswer: true,
                        type: "onyomi"
                    )
                ]
            ),
            makeLessonQueueItem(
                assignmentID: 45,
                subjectID: 103,
                object: "radical",
                level: 2,
                meaning: "New"
            )
        ]
        repository.lessonSession = LessonSessionSnapshot(
            remainingAssignmentIDs: [43, 44],
            totalAssignmentCount: 2,
            phase: .quizzing,
            questionType: .meaning,
            quizPrompts: [
                LessonQuizPromptSnapshot(assignmentID: 43, questionType: .meaning),
                LessonQuizPromptSnapshot(assignmentID: 44, questionType: .reading)
            ],
            draftAnswer: "Draft for missing assignment"
        )

        await sut.load()

        XCTAssertEqual(sut.state, .quizzing)
        XCTAssertEqual(sut.currentSubject?.id, 102)
        XCTAssertEqual(sut.questionLabel, "Reading")
        XCTAssertEqual(sut.progressText, "2/2")
        XCTAssertEqual(sut.userAnswer, "")
        XCTAssertEqual(repository.lessonSession?.remainingAssignmentIDs, [44])
        XCTAssertEqual(
            repository.lessonSession?.quizPrompts,
            [LessonQuizPromptSnapshot(assignmentID: 44, questionType: .reading)]
        )
        XCTAssertNil(repository.lessonSession?.draftAnswer)
        XCTAssertTrue(repository.attemptedLessonAssignmentIDs.isEmpty)
    }

    func test_load_whenNoncurrentSavedAssignmentDisappears_preservesCurrentDraftAndPromptSide() async {
        repository.mockQueue = [
            makeLessonQueueItem(
                assignmentID: 44,
                subjectID: 102,
                object: "kanji",
                level: 1,
                meaning: "School",
                readings: [
                    ReadingSnapshot(
                        reading: "こう",
                        primary: true,
                        acceptedAnswer: true,
                        type: "onyomi"
                    )
                ]
            ),
            makeLessonQueueItem(
                assignmentID: 45,
                subjectID: 103,
                object: "radical",
                level: 2,
                meaning: "New"
            )
        ]
        repository.lessonSession = LessonSessionSnapshot(
            remainingAssignmentIDs: [44, 43],
            totalAssignmentCount: 2,
            phase: .quizzing,
            questionType: .reading,
            quizPrompts: [
                LessonQuizPromptSnapshot(assignmentID: 44, questionType: .reading),
                LessonQuizPromptSnapshot(assignmentID: 43, questionType: .meaning)
            ],
            draftAnswer: "ko"
        )

        await sut.load()

        XCTAssertEqual(sut.currentSubject?.id, 102)
        XCTAssertEqual(sut.questionLabel, "Reading")
        XCTAssertEqual(sut.userAnswer, "ko")
        XCTAssertEqual(repository.lessonSession?.remainingAssignmentIDs, [44])
        XCTAssertEqual(
            repository.lessonSession?.quizPrompts,
            [LessonQuizPromptSnapshot(assignmentID: 44, questionType: .reading)]
        )
        XCTAssertEqual(repository.lessonSession?.draftAnswer, "ko")
        XCTAssertTrue(repository.attemptedLessonAssignmentIDs.isEmpty)
    }

    func test_load_whenNoSavedAssignmentSurvives_startsFreshQueueWithFreshProgress() async {
        repository.mockQueue = [
            makeLessonQueueItem(
                assignmentID: 45,
                subjectID: 103,
                object: "radical",
                level: 2,
                meaning: "New"
            )
        ]
        repository.lessonSession = LessonSessionSnapshot(
            remainingAssignmentIDs: [43, 44],
            totalAssignmentCount: 5,
            phase: .quizzing,
            questionType: .reading,
            quizPrompts: [
                LessonQuizPromptSnapshot(assignmentID: 43, questionType: .reading),
                LessonQuizPromptSnapshot(assignmentID: 44, questionType: .meaning)
            ],
            draftAnswer: "stale"
        )

        await sut.load()

        XCTAssertEqual(sut.state, .studying)
        XCTAssertEqual(sut.currentSubject?.id, 103)
        XCTAssertEqual(sut.progressText, "1/1")
        XCTAssertEqual(repository.lessonSession?.remainingAssignmentIDs, [45])
        XCTAssertEqual(repository.lessonSession?.totalAssignmentCount, 1)
        XCTAssertNil(repository.lessonSession?.draftAnswer)
        XCTAssertTrue(repository.attemptedLessonAssignmentIDs.isEmpty)
    }

    func test_load_whenCurrentStudyAssignmentDisappears_resumesNextSavedSubjectOnly() async {
        repository.mockQueue = [
            makeLessonQueueItem(
                assignmentID: 44,
                subjectID: 102,
                object: "radical",
                level: 1,
                meaning: "Next Saved"
            ),
            makeLessonQueueItem(
                assignmentID: 45,
                subjectID: 103,
                object: "radical",
                level: 2,
                meaning: "New"
            )
        ]
        repository.lessonSession = LessonSessionSnapshot(
            remainingAssignmentIDs: [43, 44],
            totalAssignmentCount: 2,
            phase: .studying,
            questionType: .meaning,
            currentStudyAssignmentID: 43
        )

        await sut.load()

        XCTAssertEqual(sut.state, .studying)
        XCTAssertEqual(sut.currentSubject?.id, 102)
        XCTAssertEqual(sut.progressText, "2/2")
        XCTAssertFalse(sut.canStudyNextSubject)
        XCTAssertEqual(repository.lessonSession?.remainingAssignmentIDs, [44])
        XCTAssertEqual(repository.lessonSession?.currentStudyAssignmentID, 44)
        XCTAssertTrue(repository.attemptedLessonAssignmentIDs.isEmpty)
    }

    func test_load_whenOriginalCurrentDisappears_dropsStaleGradedStateForPromotedSurvivor() async {
        repository.mockQueue = [
            makeLessonQueueItem(
                assignmentID: 44,
                subjectID: 102,
                object: "radical",
                level: 1,
                meaning: "Survivor"
            ),
            makeLessonQueueItem(
                assignmentID: 45,
                subjectID: 103,
                object: "radical",
                level: 2,
                meaning: "New"
            )
        ]
        repository.lessonSession = LessonSessionSnapshot(
            remainingAssignmentIDs: [43, 44],
            totalAssignmentCount: 2,
            phase: .quizzing,
            questionType: .meaning,
            quizPrompts: [
                LessonQuizPromptSnapshot(assignmentID: 43, questionType: .meaning),
                LessonQuizPromptSnapshot(assignmentID: 44, questionType: .meaning)
            ],
            gradedCorrectAnswer: LessonGradedCorrectAnswerSnapshot(
                assignmentID: 44,
                questionType: .meaning,
                submittedAnswer: "Survivor",
                requiresAssignmentCompletion: true
            )
        )

        await sut.load()

        XCTAssertEqual(sut.state, .quizzing)
        XCTAssertEqual(sut.currentSubject?.id, 102)
        XCTAssertEqual(sut.feedback, .none)
        XCTAssertEqual(sut.primaryQuizActionTitle, "Submit")
        XCTAssertFalse(sut.isAwaitingCorrectAdvance)
        XCTAssertEqual(repository.lessonSession?.remainingAssignmentIDs, [44])
        XCTAssertNil(repository.lessonSession?.gradedCorrectAnswer)
        XCTAssertTrue(repository.attemptedLessonAssignmentIDs.isEmpty)
    }

    func test_load_whenEarlierPromptDisappears_preservesPendingSaveForSurvivingAssignment() async {
        repository.mockQueue = [
            makeLessonQueueItem(
                assignmentID: 44,
                subjectID: 102,
                object: "radical",
                level: 1,
                meaning: "Survivor"
            ),
            makeLessonQueueItem(
                assignmentID: 45,
                subjectID: 103,
                object: "radical",
                level: 2,
                meaning: "New"
            )
        ]
        repository.lessonSession = LessonSessionSnapshot(
            remainingAssignmentIDs: [43, 44],
            totalAssignmentCount: 2,
            phase: .quizzing,
            questionType: .meaning,
            quizPrompts: [
                LessonQuizPromptSnapshot(assignmentID: 43, questionType: .meaning),
                LessonQuizPromptSnapshot(assignmentID: 44, questionType: .meaning)
            ],
            draftAnswer: "Survivor",
            pendingCompletionAssignmentID: 44,
            submissionErrorMessage: "No internet connection."
        )

        await sut.load()

        XCTAssertEqual(sut.state, .quizzing)
        XCTAssertEqual(sut.currentSubject?.id, 102)
        XCTAssertEqual(sut.feedback, .submissionFailed("No internet connection."))
        XCTAssertEqual(sut.primaryQuizActionTitle, "Check Status")
        XCTAssertEqual(sut.userAnswer, "Survivor")
        XCTAssertEqual(repository.lessonSession?.remainingAssignmentIDs, [44])
        XCTAssertEqual(repository.lessonSession?.draftAnswer, "Survivor")
        XCTAssertEqual(repository.lessonSession?.pendingCompletionAssignmentID, 44)
        XCTAssertEqual(repository.lessonSession?.submissionErrorMessage, "No internet connection.")
        XCTAssertEqual(repository.lessonSession?.completionIntentState, .unknown)
        XCTAssertTrue(repository.reconciledLessonAssignmentIDs.isEmpty)
        XCTAssertTrue(repository.attemptedLessonAssignmentIDs.isEmpty)

        await sut.retryPendingCompletion()
        XCTAssertEqual(repository.reconciledLessonAssignmentIDs, [44])
        XCTAssertEqual(sut.primaryQuizActionTitle, "Retry Save")
        XCTAssertEqual(repository.lessonSession?.pendingCompletionAssignmentID, 44)
        XCTAssertTrue(repository.attemptedLessonAssignmentIDs.isEmpty)
    }

    func test_load_whenSavedRadicalPromptIsReading_regeneratesMeaningPromptAndPersistsRepair() async {
        repository.mockQueue = [
            makeLessonQueueItem(
                assignmentID: 44,
                subjectID: 102,
                object: "radical",
                level: 1,
                meaning: "Survivor"
            )
        ]
        repository.lessonSession = LessonSessionSnapshot(
            remainingAssignmentIDs: [44],
            totalAssignmentCount: 1,
            phase: .quizzing,
            questionType: .reading,
            quizPrompts: [
                LessonQuizPromptSnapshot(assignmentID: 44, questionType: .reading)
            ],
            draftAnswer: "invalid reading draft"
        )

        await sut.load()

        XCTAssertEqual(sut.state, .quizzing)
        XCTAssertEqual(sut.currentSubject?.id, 102)
        XCTAssertEqual(sut.questionLabel, "Radical Name")
        XCTAssertEqual(sut.primaryQuizActionTitle, "Submit")
        XCTAssertEqual(sut.userAnswer, "")
        XCTAssertEqual(
            repository.lessonSession?.quizPrompts,
            [LessonQuizPromptSnapshot(assignmentID: 44, questionType: .meaning)]
        )
        XCTAssertEqual(repository.lessonSession?.questionType, .meaning)
        XCTAssertNil(repository.lessonSession?.draftAnswer)
        XCTAssertTrue(repository.attemptedLessonAssignmentIDs.isEmpty)
    }

    func test_load_whenSavedErrorHasNoPendingCompletion_clearsAndPersistsOrphanError() async {
        repository.mockQueue = [
            makeLessonQueueItem(
                assignmentID: 44,
                subjectID: 102,
                object: "radical",
                level: 1,
                meaning: "Survivor"
            )
        ]
        repository.lessonSession = LessonSessionSnapshot(
            remainingAssignmentIDs: [44],
            totalAssignmentCount: 1,
            phase: .quizzing,
            questionType: .meaning,
            quizPrompts: [
                LessonQuizPromptSnapshot(assignmentID: 44, questionType: .meaning)
            ],
            submissionErrorMessage: "Orphaned save error"
        )

        await sut.load()

        XCTAssertEqual(sut.state, .quizzing)
        XCTAssertEqual(sut.feedback, .none)
        XCTAssertEqual(sut.primaryQuizActionTitle, "Submit")
        XCTAssertNil(repository.lessonSession?.pendingCompletionAssignmentID)
        XCTAssertNil(repository.lessonSession?.submissionErrorMessage)
        XCTAssertTrue(repository.attemptedLessonAssignmentIDs.isEmpty)
    }

    func test_load_whenPendingCompletionTargetsNonterminalMeaning_restoresConservativeTerminalStatusLock() async {
        let meaningPrompt = LessonQuizPromptSnapshot(assignmentID: 44, questionType: .meaning)
        let readingPrompt = LessonQuizPromptSnapshot(assignmentID: 44, questionType: .reading)
        repository.mockQueue = [
            makeLessonQueueItem(
                assignmentID: 44,
                subjectID: 102,
                object: "kanji",
                level: 1,
                meaning: "School",
                readings: [
                    ReadingSnapshot(
                        reading: "こう",
                        primary: true,
                        acceptedAnswer: true,
                        type: "onyomi"
                    )
                ]
            )
        ]
        repository.lessonSession = LessonSessionSnapshot(
            remainingAssignmentIDs: [44],
            totalAssignmentCount: 1,
            phase: .quizzing,
            questionType: .meaning,
            quizPrompts: [meaningPrompt, readingPrompt],
            draftAnswer: "School",
            pendingCompletionAssignmentID: 44,
            submissionErrorMessage: "No internet connection."
        )

        await sut.load()

        XCTAssertEqual(sut.state, .quizzing)
        XCTAssertEqual(sut.questionLabel, "Reading")
        XCTAssertEqual(sut.primaryQuizActionTitle, "Check Status")
        XCTAssertEqual(sut.userAnswer, "School")
        XCTAssertEqual(repository.lessonSession?.quizPrompts, [readingPrompt])
        XCTAssertEqual(repository.lessonSession?.pendingCompletionAssignmentID, 44)
        XCTAssertEqual(repository.lessonSession?.completionIntentState, .unknown)
        XCTAssertEqual(repository.lessonSession?.submissionErrorMessage, "No internet connection.")
        XCTAssertTrue(repository.attemptedLessonAssignmentIDs.isEmpty)
    }

    func test_load_whenTerminalPendingCompletionHasBlankAnswer_preservesStatusLockWithoutMutation() async {
        let terminalPrompt = LessonQuizPromptSnapshot(
            assignmentID: 44,
            questionType: .meaning
        )
        repository.mockQueue = [
            makeLessonQueueItem(
                assignmentID: 44,
                subjectID: 102,
                object: "radical",
                level: 1,
                meaning: "Survivor"
            )
        ]
        repository.lessonSession = LessonSessionSnapshot(
            remainingAssignmentIDs: [44],
            totalAssignmentCount: 1,
            phase: .quizzing,
            questionType: .meaning,
            quizPrompts: [terminalPrompt],
            draftAnswer: "   \n",
            pendingCompletionAssignmentID: 44,
            submissionErrorMessage: "No internet connection."
        )

        await sut.load()

        XCTAssertEqual(sut.state, .quizzing)
        XCTAssertEqual(sut.feedback, .submissionFailed("No internet connection."))
        XCTAssertEqual(sut.primaryQuizActionTitle, "Check Status")
        XCTAssertEqual(sut.userAnswer, "")
        XCTAssertEqual(repository.lessonSession?.quizPrompts, [terminalPrompt])
        XCTAssertNil(repository.lessonSession?.draftAnswer)
        XCTAssertEqual(repository.lessonSession?.pendingCompletionAssignmentID, 44)
        XCTAssertEqual(repository.lessonSession?.completionIntentState, .unknown)
        XCTAssertEqual(repository.lessonSession?.submissionErrorMessage, "No internet connection.")
        XCTAssertTrue(repository.attemptedLessonAssignmentIDs.isEmpty)
    }

    func test_load_whenLaterPromptSideIsInvalid_repairsOnlyLaterPromptAndKeepsCurrentGrade() async {
        let currentPrompt = LessonQuizPromptSnapshot(assignmentID: 44, questionType: .reading)
        let repairedLaterPrompt = LessonQuizPromptSnapshot(assignmentID: 45, questionType: .meaning)
        let gradedAnswer = LessonGradedCorrectAnswerSnapshot(
            assignmentID: 44,
            questionType: .reading,
            submittedAnswer: "こう",
            requiresAssignmentCompletion: true
        )
        repository.mockQueue = [
            makeLessonQueueItem(
                assignmentID: 44,
                subjectID: 102,
                object: "kanji",
                level: 1,
                meaning: "School",
                readings: [
                    ReadingSnapshot(
                        reading: "こう",
                        primary: true,
                        acceptedAnswer: true,
                        type: "onyomi"
                    )
                ]
            ),
            makeLessonQueueItem(
                assignmentID: 45,
                subjectID: 103,
                object: "radical",
                level: 2,
                meaning: "Later"
            )
        ]
        repository.lessonSession = LessonSessionSnapshot(
            remainingAssignmentIDs: [44, 45],
            totalAssignmentCount: 2,
            phase: .quizzing,
            questionType: .reading,
            quizPrompts: [
                currentPrompt,
                LessonQuizPromptSnapshot(assignmentID: 45, questionType: .reading)
            ],
            gradedCorrectAnswer: gradedAnswer
        )

        await sut.load()

        XCTAssertEqual(sut.state, .quizzing)
        XCTAssertEqual(sut.currentSubject?.id, 102)
        XCTAssertEqual(sut.questionLabel, "Reading")
        XCTAssertEqual(sut.progressText, "1/2")
        XCTAssertEqual(sut.feedback, .correct)
        XCTAssertEqual(sut.primaryQuizActionTitle, "Continue")
        XCTAssertTrue(sut.isAwaitingCorrectAdvance)
        XCTAssertEqual(repository.lessonSession?.quizPrompts, [currentPrompt, repairedLaterPrompt])
        XCTAssertEqual(repository.lessonSession?.gradedCorrectAnswer, gradedAnswer)
        XCTAssertTrue(repository.attemptedLessonAssignmentIDs.isEmpty)
    }

    func test_load_afterCorrectTerminalPrompt_restoresGradedResultAndCompletionIntent() async {
        repository.mockQueue = [
            makeLessonQueueItem(
                assignmentID: 43,
                subjectID: 101,
                object: "radical",
                level: 1,
                meaning: "Ground"
            )
        ]
        repository.completeLessonFailuresRemaining = 1
        repository.completeLessonError = NSError(
            domain: "LessonSessionViewModelTests",
            code: -1009,
            userInfo: [NSLocalizedDescriptionKey: "The Internet connection appears to be offline."]
        )

        await sut.load()
        await sut.startQuiz()
        sut.userAnswer = "Ground"
        await sut.submitCurrentAnswer()

        let resumed = LessonSessionViewModel(
            repository: repository,
            studyMaterialRepository: studyMaterialRepository
        )
        await resumed.load()

        XCTAssertEqual(resumed.feedback, .correct)
        XCTAssertEqual(resumed.primaryQuizActionTitle, "Continue")
        XCTAssertTrue(resumed.isAwaitingCorrectAdvance)
        XCTAssertTrue(resumed.continuingStartsAssignment)
        XCTAssertTrue(repository.attemptedLessonAssignmentIDs.isEmpty)

        await resumed.continueAfterCorrectAnswer()

        XCTAssertEqual(repository.attemptedLessonAssignmentIDs, [43])
        XCTAssertEqual(resumed.primaryQuizActionTitle, "Check Status")
        XCTAssertEqual(resumed.userAnswer, "Ground")
        XCTAssertEqual(
            resumed.feedback,
            .submissionFailed("The Internet connection appears to be offline.")
        )

        repository.lessonCompletionReconciliation = .confirmedStarted
        await resumed.retryPendingCompletion()

        XCTAssertEqual(resumed.state, .complete)
        XCTAssertEqual(repository.attemptedLessonAssignmentIDs, [43])
        XCTAssertEqual(repository.reconciledLessonAssignmentIDs, [43])
        XCTAssertTrue(repository.completedLessonAssignmentIDs.isEmpty)
    }

    func test_lessonSessionSnapshot_whenGradedCorrectPayloadIsAbsent_decodesLegacyJSON() throws {
        let legacyJSON = Data(
            """
            {
              "remainingAssignmentIDs": [43],
              "totalAssignmentCount": 1,
              "phase": "quizzing",
              "questionType": "meaning",
              "quizPrompts": [
                { "assignmentID": 43, "questionType": "meaning" }
              ]
            }
            """.utf8
        )

        let snapshot = try JSONDecoder().decode(LessonSessionSnapshot.self, from: legacyJSON)

        XCTAssertEqual(snapshot.remainingAssignmentIDs, [43])
        XCTAssertEqual(snapshot.phase, .quizzing)
        XCTAssertEqual(snapshot.questionType, .meaning)
        XCTAssertEqual(snapshot.quizPrompts?.first?.assignmentID, 43)
    }

    func test_lessonSessionSnapshot_whenLegacyPendingCompletionIsDecoded_migratesToUnknownIntent() throws {
        let legacyJSON = Data(
            """
            {
              "remainingAssignmentIDs": [43],
              "totalAssignmentCount": 1,
              "phase": "quizzing",
              "questionType": "meaning",
              "quizPrompts": [
                { "assignmentID": 43, "questionType": "meaning" }
              ],
              "draftAnswer": "Ground",
              "pendingCompletionAssignmentID": 43,
              "submissionErrorMessage": "The response was lost."
            }
            """.utf8
        )

        let snapshot = try JSONDecoder().decode(LessonSessionSnapshot.self, from: legacyJSON)

        XCTAssertEqual(snapshot.pendingCompletionAssignmentID, 43)
        XCTAssertEqual(snapshot.completionIntentState, .unknown)
    }

    func test_load_whenPendingCompletionHasNoDraft_preservesUnknownLockAndStatusAction() async {
        repository.mockQueue = [
            makeLessonQueueItem(
                assignmentID: 43,
                subjectID: 101,
                object: "radical",
                level: 1,
                meaning: "Ground"
            )
        ]
        repository.lessonSession = LessonSessionSnapshot(
            remainingAssignmentIDs: [43],
            totalAssignmentCount: 1,
            phase: .quizzing,
            questionType: .meaning,
            quizPrompts: nil,
            draftAnswer: nil,
            pendingCompletionAssignmentID: 43,
            submissionErrorMessage: "The response was lost."
        )

        await sut.load()

        XCTAssertEqual(sut.state, .quizzing)
        XCTAssertEqual(sut.pendingCompletionAssignmentID, 43)
        XCTAssertEqual(sut.completionIntentState, .unknown)
        XCTAssertEqual(sut.primaryQuizActionTitle, "Check Status")
        XCTAssertEqual(repository.lessonSession?.pendingCompletionAssignmentID, 43)
        XCTAssertEqual(repository.attemptedLessonAssignmentIDs, [])
    }

    func test_load_whenPendingCompletionAndMeaningLookupFail_prioritizesStatusRecoveryCopyAndAction() async {
        repository.mockQueue = [
            makeLessonQueueItem(
                assignmentID: 43,
                subjectID: 101,
                object: "radical",
                level: 1,
                meaning: "Ground"
            )
        ]
        repository.lessonSession = LessonSessionSnapshot(
            remainingAssignmentIDs: [43],
            totalAssignmentCount: 1,
            phase: .quizzing,
            questionType: .meaning,
            quizPrompts: [
                LessonQuizPromptSnapshot(assignmentID: 43, questionType: .meaning)
            ],
            pendingCompletionAssignmentID: 43,
            submissionErrorMessage: "The response was lost."
        )
        studyMaterialRepository.error = NetworkError.noConnection

        await sut.load()

        XCTAssertTrue(sut.isAwaitingSubmissionRetry)
        XCTAssertEqual(sut.primaryQuizActionTitle, "Check Status")
        XCTAssertNil(sut.answerLookupErrorMessage)
        XCTAssertFalse(sut.isMeaningAnswerSourcePending)
        XCTAssertTrue(sut.canPerformPrimaryQuizAction)

        repository.lessonCompletionReconciliation = .confirmedStarted
        await sut.retryPendingCompletion()

        XCTAssertEqual(repository.reconciledLessonAssignmentIDs, [43])
        XCTAssertNil(sut.pendingCompletionAssignmentID)
    }

    func test_load_whenPendingCompletionIsMissingFromNonemptyQueue_preservesStatusRecovery() async {
        repository.mockQueue = [
            makeLessonQueueItem(
                assignmentID: 44,
                subjectID: 102,
                object: "kanji",
                level: 1,
                meaning: "Origin"
            )
        ]
        repository.lessonSession = LessonSessionSnapshot(
            remainingAssignmentIDs: [43, 44],
            totalAssignmentCount: 2,
            phase: .quizzing,
            questionType: .meaning,
            quizPrompts: [
                LessonQuizPromptSnapshot(assignmentID: 43, questionType: .meaning),
                LessonQuizPromptSnapshot(assignmentID: 44, questionType: .meaning)
            ],
            draftAnswer: nil,
            pendingCompletionAssignmentID: 43,
            submissionErrorMessage: "The response was lost."
        )

        await sut.load()

        guard case .failed = sut.state else {
            return XCTFail("A missing pending assignment must remain visibly locked.")
        }
        XCTAssertEqual(sut.pendingCompletionAssignmentID, 43)
        XCTAssertEqual(sut.primaryQuizActionTitle, "Check Status")
        XCTAssertEqual(repository.lessonSession?.pendingCompletionAssignmentID, 43)

        repository.lessonCompletionReconciliation = .confirmedStarted
        await sut.retryPendingCompletion()

        XCTAssertEqual(repository.reconciledLessonAssignmentIDs, [43])
        XCTAssertNil(sut.pendingCompletionAssignmentID)
        XCTAssertEqual(sut.state, .quizzing)
        XCTAssertEqual(sut.currentSubject?.id, 102)
    }

    func test_load_whenGradedCorrectPayloadTargetsStaleAssignment_doesNotAdvanceCurrentLesson() async {
        repository.mockQueue = [
            makeLessonQueueItem(
                assignmentID: 43,
                subjectID: 101,
                object: "radical",
                level: 1,
                meaning: "Ground"
            )
        ]
        repository.lessonSession = LessonSessionSnapshot(
            remainingAssignmentIDs: [43],
            totalAssignmentCount: 1,
            phase: .quizzing,
            questionType: .meaning,
            quizPrompts: [
                LessonQuizPromptSnapshot(assignmentID: 43, questionType: .meaning)
            ],
            gradedCorrectAnswer: LessonGradedCorrectAnswerSnapshot(
                assignmentID: 99,
                questionType: .meaning,
                submittedAnswer: "Ground",
                requiresAssignmentCompletion: true
            )
        )

        await sut.load()
        await sut.continueAfterCorrectAnswer()

        XCTAssertEqual(sut.state, .quizzing)
        XCTAssertEqual(sut.currentSubject?.id, 101)
        XCTAssertEqual(sut.feedback, .none)
        XCTAssertEqual(sut.primaryQuizActionTitle, "Submit")
        XCTAssertFalse(sut.isAwaitingCorrectAdvance)
        XCTAssertNil(repository.lessonSession?.gradedCorrectAnswer)
        XCTAssertTrue(repository.attemptedLessonAssignmentIDs.isEmpty)
    }

    func test_load_whenPairedMeaningPayloadClaimsTerminalCompletion_doesNotSkipReading() async {
        repository.mockQueue = [
            LessonQueueItemSnapshot(
                assignmentID: 45,
                subject: SubjectSnapshot(
                    id: 103,
                    object: "kanji",
                    characters: "校",
                    slug: "school",
                    level: 1,
                    meanings: [MeaningSnapshot(meaning: "School", primary: true, acceptedAnswer: true)],
                    readings: [ReadingSnapshot(reading: "こう", primary: true, acceptedAnswer: true)]
                )
            )
        ]
        repository.lessonSession = LessonSessionSnapshot(
            remainingAssignmentIDs: [45],
            totalAssignmentCount: 1,
            phase: .quizzing,
            questionType: .meaning,
            quizPrompts: [
                LessonQuizPromptSnapshot(assignmentID: 45, questionType: .meaning),
                LessonQuizPromptSnapshot(assignmentID: 45, questionType: .reading)
            ],
            gradedCorrectAnswer: LessonGradedCorrectAnswerSnapshot(
                assignmentID: 45,
                questionType: .meaning,
                submittedAnswer: "School",
                requiresAssignmentCompletion: true
            )
        )

        await sut.load()
        await sut.continueAfterCorrectAnswer()

        XCTAssertEqual(sut.state, .quizzing)
        XCTAssertEqual(sut.currentSubject?.id, 103)
        XCTAssertEqual(sut.questionLabel, "Meaning")
        XCTAssertEqual(sut.feedback, .none)
        XCTAssertEqual(sut.primaryQuizActionTitle, "Submit")
        XCTAssertNil(repository.lessonSession?.gradedCorrectAnswer)
        XCTAssertTrue(repository.attemptedLessonAssignmentIDs.isEmpty)
    }

    func test_load_whenTerminalPayloadHasTrailingAssignmentPrompt_doesNotCompleteLesson() async {
        repository.mockQueue = [
            LessonQueueItemSnapshot(
                assignmentID: 45,
                subject: SubjectSnapshot(
                    id: 103,
                    object: "kanji",
                    characters: "校",
                    slug: "school",
                    level: 1,
                    meanings: [MeaningSnapshot(meaning: "School", primary: true, acceptedAnswer: true)],
                    readings: [ReadingSnapshot(reading: "こう", primary: true, acceptedAnswer: true)]
                )
            )
        ]
        repository.lessonSession = LessonSessionSnapshot(
            remainingAssignmentIDs: [45],
            totalAssignmentCount: 1,
            phase: .quizzing,
            questionType: .reading,
            quizPrompts: [
                LessonQuizPromptSnapshot(assignmentID: 45, questionType: .reading),
                LessonQuizPromptSnapshot(assignmentID: 45, questionType: .meaning)
            ],
            gradedCorrectAnswer: LessonGradedCorrectAnswerSnapshot(
                assignmentID: 45,
                questionType: .reading,
                submittedAnswer: "こう",
                requiresAssignmentCompletion: true
            )
        )

        await sut.load()
        await sut.continueAfterCorrectAnswer()

        XCTAssertEqual(sut.state, .quizzing)
        XCTAssertEqual(sut.currentSubject?.id, 103)
        XCTAssertEqual(sut.questionLabel, "Reading")
        XCTAssertEqual(sut.feedback, .none)
        XCTAssertEqual(sut.primaryQuizActionTitle, "Submit")
        XCTAssertNil(repository.lessonSession?.gradedCorrectAnswer)
        XCTAssertTrue(repository.attemptedLessonAssignmentIDs.isEmpty)
    }

    func test_pronunciationOptions_withDuplicateDeliveryEncodings_preservesVoiceOrderBeforeRandomSelection() async throws {
        repository.studySettings = StudySettingsSnapshot(
            pronunciationVoicePreference: .random,
            lessonAudioAutoplay: false,
            reviewAudioAutoplay: false,
            extraStudyAudioAutoplay: false,
            lessonBatchSize: 5,
            undoButtonEnabled: true,
            lastSyncDate: nil
        )
        repository.mockQueue = [
            LessonQueueItemSnapshot(
                assignmentID: 46,
                subject: SubjectSnapshot(
                    id: 200,
                    object: "vocabulary",
                    characters: "学校",
                    slug: "school",
                    level: 1,
                    meanings: [MeaningSnapshot(meaning: "School", primary: true, acceptedAnswer: true)],
                    readings: [ReadingSnapshot(reading: "がっこう", primary: true, acceptedAnswer: true)],
                    pronunciationAudios: [
                        makePronunciationAudio(
                            name: "Kyoko",
                            gender: "female",
                            actorID: 2,
                            sourceID: 12,
                            contentType: "audio/ogg",
                            url: "https://files.wanikani.com/kyoko-school.ogg"
                        ),
                        makePronunciationAudio(
                            name: "Kenichi",
                            gender: "male",
                            actorID: 1,
                            sourceID: 11,
                            contentType: "audio/ogg",
                            url: "https://files.wanikani.com/kenichi-school.ogg"
                        ),
                        makePronunciationAudio(
                            name: "Kenichi",
                            gender: "male",
                            actorID: 1,
                            sourceID: 11,
                            contentType: "audio/mpeg",
                            url: "https://files.wanikani.com/kenichi-school.mp3"
                        ),
                        makePronunciationAudio(
                            name: "Kyoko",
                            gender: "female",
                            actorID: 2,
                            sourceID: 12,
                            contentType: "audio/mpeg",
                            url: "https://files.wanikani.com/kyoko-school.mp3"
                        )
                    ]
                )
            )
        ]
        let sut = LessonSessionViewModel(
            repository: repository,
            studyMaterialRepository: studyMaterialRepository,
            pronunciationSelectionSeed: 0
        )

        await sut.load()

        XCTAssertEqual(sut.pronunciationOptions.count, 2)
        XCTAssertEqual(
            sut.pronunciationOptions.first?.audio.url,
            "https://files.wanikani.com/kyoko-school.mp3"
        )
        XCTAssertEqual(
            sut.pronunciationOptions.last?.audio.url,
            "https://files.wanikani.com/kenichi-school.mp3"
        )
        XCTAssertEqual(
            try XCTUnwrap(sut.pronunciationAudioURL).absoluteString,
            "https://files.wanikani.com/kyoko-school.mp3"
        )
    }

    func test_pronunciationOptions_withInvalidPreferredURLs_fallsBackWithoutReorderingValidVoices() async {
        repository.mockQueue = [
            LessonQueueItemSnapshot(
                assignmentID: 4_601,
                subject: SubjectSnapshot(
                    id: 20_001,
                    object: "vocabulary",
                    characters: "学校",
                    slug: "school",
                    level: 1,
                    meanings: [MeaningSnapshot(meaning: "School", primary: true, acceptedAnswer: true)],
                    readings: [ReadingSnapshot(reading: "がっこう", primary: true, acceptedAnswer: true)],
                    pronunciationAudios: [
                        makePronunciationAudio(
                            name: "Kyoko",
                            gender: "female",
                            actorID: 2,
                            sourceID: 12,
                            contentType: "audio/mpeg",
                            url: "javascript:alert(1)"
                        ),
                        makePronunciationAudio(
                            name: "Kenichi",
                            gender: "male",
                            actorID: 1,
                            sourceID: 11,
                            contentType: "audio/mpeg",
                            url: "kenichi-school.mp3"
                        ),
                        makePronunciationAudio(
                            name: "Kyoko",
                            gender: "female",
                            actorID: 2,
                            sourceID: 12,
                            contentType: "audio/wav",
                            url: "https://files.wanikani.com/kyoko-school.wav"
                        ),
                        makePronunciationAudio(
                            name: "Fixture Voice",
                            gender: "female",
                            actorID: 3,
                            sourceID: 13,
                            contentType: "audio/wav",
                            url: "file:///tmp/lesson-fixture.wav"
                        )
                    ]
                )
            )
        ]

        let fixtureViewModel = LessonSessionViewModel(
            repository: repository,
            studyMaterialRepository: studyMaterialRepository,
            pronunciationAssetPolicy: .hermeticFixture
        )
        await fixtureViewModel.load()

        XCTAssertEqual(
            fixtureViewModel.pronunciationOptions.map(\.audio.url),
            [
                "https://files.wanikani.com/kyoko-school.wav",
                "file:///tmp/lesson-fixture.wav"
            ]
        )
        XCTAssertEqual(
            fixtureViewModel.pronunciationOptions.map(\.voiceName),
            ["Kyoko", "Fixture Voice"]
        )
    }

    func test_lessonPronunciationOption_exposesStableDistinctAccessibilityIdentityAndVoiceMetadata() {
        let kenichi = LessonPronunciationOption(
            audio: makePronunciationAudio(
                name: "Kenichi",
                gender: "male",
                actorID: 1,
                sourceID: 11,
                description: "Tokyo accent, male",
                url: "file:///tmp/lesson-kenichi.wav"
            ),
            ordinal: 0
        )
        let kyoko = LessonPronunciationOption(
            audio: makePronunciationAudio(
                name: "Kyoko",
                gender: "female",
                actorID: 2,
                sourceID: 12,
                description: "Tokyo accent, female",
                url: "file:///tmp/lesson-kyoko.wav"
            ),
            ordinal: 1
        )

        XCTAssertEqual(
            kenichi.accessibilityIdentifier,
            "lesson-pronunciation-voice-1-source-11"
        )
        XCTAssertEqual(kenichi.actionTitle(isPlaying: false), "Play Kenichi")
        XCTAssertEqual(kenichi.actionTitle(isPlaying: true), "Stop Kenichi")
        XCTAssertEqual(kenichi.accessibilityValue, "Tokyo accent, male")
        XCTAssertEqual(kyoko.accessibilityValue, "Tokyo accent, female")
        XCTAssertNotEqual(kenichi.accessibilityIdentifier, kyoko.accessibilityIdentifier)
    }

    func test_load_afterMeaningAnswer_resumesReadingQuizForSameSubject() async {
        repository.studySettings = StudySettingsSnapshot(
            pronunciationVoicePreference: .feminineOnly,
            lessonAudioAutoplay: true,
            reviewAudioAutoplay: false,
            extraStudyAudioAutoplay: false,
            lessonBatchSize: 5,
            undoButtonEnabled: true,
            lastSyncDate: nil
        )
        repository.mockQueue = [
            LessonQueueItemSnapshot(
                assignmentID: 45,
                subject: SubjectSnapshot(
                    id: 103,
                    object: "kanji",
                    characters: "校",
                    slug: "school",
                    level: 1,
                    meanings: [MeaningSnapshot(meaning: "School", primary: true, acceptedAnswer: true)],
                    readings: [
                        ReadingSnapshot(
                            reading: "こう",
                            primary: true,
                            acceptedAnswer: true,
                            type: "onyomi"
                        )
                    ],
                    pronunciationAudios: [
                        PronunciationAudio(
                            url: "https://files.wanikani.com/kenichi-school.mp3",
                            contentType: "audio/mpeg",
                            metadata: AudioMetadata(
                                gender: "male",
                                sourceID: 1,
                                pronunciation: "こう",
                                voiceActorID: 1,
                                voiceActorName: "Kenichi",
                                voiceDescription: "Fixture voice"
                            )
                        ),
                        PronunciationAudio(
                            url: "https://files.wanikani.com/kyoko-school.mp3",
                            contentType: "audio/mpeg",
                            metadata: AudioMetadata(
                                gender: "female",
                                sourceID: 2,
                                pronunciation: "こう",
                                voiceActorID: 2,
                                voiceActorName: "Kyoko",
                                voiceDescription: "Fixture voice"
                            )
                        )
                    ]
                )
            )
        ]

        await sut.load()
        XCTAssertEqual(
            sut.pronunciationAudioURL?.absoluteString,
            "https://files.wanikani.com/kyoko-school.mp3"
        )
        await sut.startQuiz()
        sut.userAnswer = "School"
        await sut.submitCurrentAnswer()

        let resumed = LessonSessionViewModel(
            repository: repository,
            studyMaterialRepository: studyMaterialRepository
        )
        await resumed.load()

        XCTAssertEqual(resumed.state, .quizzing)
        XCTAssertEqual(resumed.currentSubject?.id, 103)
        XCTAssertEqual(resumed.questionLabel, "Meaning")
        XCTAssertEqual(resumed.feedback, .correct)
        XCTAssertEqual(resumed.primaryQuizActionTitle, "Continue")
        XCTAssertTrue(resumed.shouldAutoplayAudio)
        XCTAssertNil(resumed.pronunciationAudioURL, "Audio must not reveal the reading before an answer.")

        await resumed.continueAfterCorrectAnswer()

        XCTAssertEqual(resumed.questionLabel, "Reading")
        XCTAssertEqual(resumed.feedback, .none)
        XCTAssertTrue(resumed.shouldAutoplayAudio)
        XCTAssertNil(resumed.pronunciationAudioURL, "Audio must not reveal the reading before an answer.")
        guard case .katakana? = resumed.readingInputScript else {
            return XCTFail("On’yomi lesson readings should use Katakana input conversion.")
        }
    }

    func test_kanaChartEdits_preserveReadingOwnerAndRestoreUnicodeDraftWithoutGrading() async throws {
        repository.mockQueue = [
            makeLessonQueueItem(
                assignmentID: 44, subjectID: 102, object: "vocabulary", level: 1,
                meaning: "School",
                readings: [ReadingSnapshot(reading: "がっこう", primary: true, acceptedAnswer: true)]
            )
        ]
        repository.lessonSession = LessonSessionSnapshot(
            remainingAssignmentIDs: [44], totalAssignmentCount: 1,
            phase: .quizzing, questionType: .reading,
            quizPrompts: [LessonQuizPromptSnapshot(assignmentID: 44, questionType: .reading)],
            draftAnswer: "ほn"
        )
        await sut.load()
        let owner = try XCTUnwrap(sut.kanaChartOwner)
        XCTAssertEqual(sut.userAnswer, "ほn", "Opening the chart must not finalize the draft.")

        sut.appendKana("や", owner: owner)
        XCTAssertEqual(sut.userAnswer, "ほんや")
        sut.appendKana("か\u{3099}", owner: owner)
        sut.deleteLastKana(owner: owner)
        XCTAssertEqual(sut.userAnswer, "ほんや", "Backspace must remove the combining dakuten with its kana.")
        XCTAssertEqual(sut.kanaChartOwner, owner)
        XCTAssertEqual(sut.feedback, .none)
        XCTAssertEqual(sut.primaryQuizActionTitle, "Submit")
        await sut.persistDraftAnswer()

        let reconstructed = LessonSessionViewModel(
            repository: repository, studyMaterialRepository: studyMaterialRepository
        )
        await reconstructed.load()
        XCTAssertEqual(reconstructed.currentSubject?.id, 102)
        XCTAssertEqual(reconstructed.questionLabel, "Reading")
        XCTAssertEqual(reconstructed.userAnswer, "ほんや")
        XCTAssertEqual(reconstructed.feedback, .none)
        let restoredOwner = try XCTUnwrap(reconstructed.kanaChartOwner)
        for _ in 0..<4 { reconstructed.deleteLastKana(owner: restoredOwner) }
        XCTAssertEqual(reconstructed.userAnswer, "", "Empty Backspace must be a no-op.")
        await reconstructed.persistDraftAnswer()

        let emptyDraft = LessonSessionViewModel(
            repository: repository, studyMaterialRepository: studyMaterialRepository
        )
        await emptyDraft.load()
        XCTAssertEqual(emptyDraft.userAnswer, "")
        XCTAssertEqual(emptyDraft.currentSubject?.id, 102)
        XCTAssertEqual(emptyDraft.questionLabel, "Reading")
        XCTAssertNotNil(emptyDraft.kanaChartOwner)
        XCTAssertEqual(emptyDraft.feedback, .none)
        XCTAssertTrue(repository.attemptedLessonAssignmentIDs.isEmpty)
        XCTAssertTrue(repository.completedLessonAssignmentIDs.isEmpty)
    }

    func test_kanaChartEdits_rejectStaleOwnerMeaningFeedbackAndReplay() async throws {
        let item = makeLessonQueueItem(
            assignmentID: 44, subjectID: 102, object: "vocabulary", level: 1,
            meaning: "School",
            readings: [ReadingSnapshot(reading: "がっこう", primary: true, acceptedAnswer: true)]
        )
        repository.mockQueue = [item]
        await sut.load()
        XCTAssertNil(sut.kanaChartOwner)
        await sut.startQuiz()
        sut.userAnswer = "school"
        XCTAssertNil(sut.kanaChartOwner, "Meaning input must not expose the reading chart.")
        await sut.submitCurrentAnswer()
        XCTAssertNil(sut.kanaChartOwner, "Correct feedback is not editable.")
        await sut.continueAfterCorrectAnswer()
        let originalOwner = try XCTUnwrap(sut.kanaChartOwner)

        // Re-loading the same reading must invalidate callbacks from the old presentation.
        await sut.load()
        let currentOwner = try XCTUnwrap(sut.kanaChartOwner)
        XCTAssertNotEqual(currentOwner, originalOwner)
        sut.userAnswer = "ほn"
        sut.appendKana("や", owner: originalOwner)
        sut.deleteLastKana(owner: originalOwner)
        XCTAssertEqual(sut.userAnswer, "ほn")

        sut.userAnswer = "いえ"
        await sut.submitCurrentAnswer()
        XCTAssertTrue(sut.isAwaitingRetryAdvance)
        XCTAssertNil(sut.kanaChartOwner)
        sut.appendKana("や", owner: currentOwner)
        sut.deleteLastKana(owner: currentOwner)
        XCTAssertEqual(sut.userAnswer, "いえ")

        repository.lessonSession = LessonSessionSnapshot(
            remainingAssignmentIDs: [44], totalAssignmentCount: 1,
            phase: .quizzing, questionType: .meaning,
            quizPrompts: [LessonQuizPromptSnapshot(assignmentID: 44, questionType: .meaning)],
            draftAnswer: "school"
        )
        await sut.load()
        XCTAssertNil(sut.kanaChartOwner)
        sut.appendKana("や", owner: currentOwner)
        sut.deleteLastKana(owner: currentOwner)
        XCTAssertEqual(sut.userAnswer, "school")

        let replay = LessonSessionViewModel(
            repository: repository, studyMaterialRepository: studyMaterialRepository,
            contentReplayRequest: LessonContentReplayRequest(
                orderedSubjectIDs: [102], subjects: [item.subject]
            )
        )
        await replay.load()
        replay.userAnswer = "unchanged"
        XCTAssertNil(replay.kanaChartOwner)
        replay.appendKana("や", owner: currentOwner)
        replay.deleteLastKana(owner: currentOwner)
        XCTAssertEqual(replay.userAnswer, "unchanged")
        XCTAssertTrue(repository.attemptedLessonAssignmentIDs.isEmpty)
        XCTAssertTrue(repository.completedLessonAssignmentIDs.isEmpty)
    }

    func test_load_afterDraftAnswerWasPersisted_restoresQuizAnswer() async {
        repository.mockQueue = [
            makeLessonQueueItem(
                assignmentID: 43,
                subjectID: 101,
                object: "radical",
                level: 1,
                meaning: "Ground"
            ),
            makeLessonQueueItem(
                assignmentID: 44,
                subjectID: 102,
                object: "kanji",
                level: 1,
                meaning: "School"
            ),
            makeLessonQueueItem(
                assignmentID: 45,
                subjectID: 103,
                object: "vocabulary",
                level: 1,
                meaning: "School"
            )
        ]
        repository.availableQueue = repository.mockQueue

        await sut.load()
        await sut.loadLessonPicker()
        sut.toggleLessonSelection(43)
        await sut.startPickedLessons()
        await sut.startQuiz()
        sut.userAnswer = "Gro"
        await sut.persistDraftAnswer()

        let resumed = LessonSessionViewModel(
            repository: repository,
            studyMaterialRepository: studyMaterialRepository
        )
        await resumed.load()

        XCTAssertEqual(resumed.state, .quizzing)
        XCTAssertEqual(resumed.currentSubject?.id, 101)
        XCTAssertEqual(resumed.questionLabel, "Radical Name")
        XCTAssertEqual(resumed.progressText, "1/1")
        XCTAssertEqual(resumed.userAnswer, "Gro")
        XCTAssertFalse(resumed.isAwaitingSubmissionRetry)
    }

    func test_persistDraftAnswer_whenOlderSaveIsDelayed_cannotOverwritePostContinueState() async {
        let queue = [
            makeLessonQueueItem(
                assignmentID: 43,
                subjectID: 101,
                object: "radical",
                level: 1,
                meaning: "Ground"
            )
        ]
        let initialSession = LessonSessionSnapshot(
            remainingAssignmentIDs: [43],
            totalAssignmentCount: 1,
            phase: .quizzing,
            questionType: .meaning,
            quizPrompts: [
                LessonQuizPromptSnapshot(assignmentID: 43, questionType: .meaning)
            ]
        )
        let controlledRepository = DelayedFirstLessonSessionPersistenceRepository(
            queue: queue,
            session: initialSession
        )
        let viewModel = LessonSessionViewModel(
            repository: controlledRepository,
            studyMaterialRepository: studyMaterialRepository
        )
        await viewModel.load()

        viewModel.userAnswer = "Dirt"
        let delayedDraftSave = Task { @MainActor in
            await viewModel.persistDraftAnswer()
        }
        await controlledRepository.waitForFirstSaveAttempt()

        viewModel.userAnswer = "Wrong"
        let answerFlow = Task { @MainActor in
            await viewModel.submitCurrentAnswer()
            await viewModel.continueAfterIncorrectAnswer()
        }

        // Give an unsequenced implementation time to finish its newer writes
        // before the deliberately delayed draft completes in reverse order.
        try? await Task.sleep(nanoseconds: 100_000_000)
        await controlledRepository.releaseFirstSave()
        await delayedDraftSave.value
        await answerFlow.value

        let savedSession = await controlledRepository.fetchLessonSession()
        XCTAssertEqual(viewModel.feedback, .none)
        XCTAssertEqual(viewModel.userAnswer, "")
        XCTAssertFalse(viewModel.isAwaitingRetryAdvance)
        XCTAssertNil(savedSession?.draftAnswer)
        XCTAssertNil(savedSession?.gradedCorrectAnswer)
        XCTAssertNil(savedSession?.gradedIncorrectAnswer)
        XCTAssertEqual(savedSession?.quizPrompts, initialSession.quizPrompts)
        let maximumConcurrentSaves = await controlledRepository.maximumConcurrentSaveCount()
        XCTAssertEqual(maximumConcurrentSaves, 1)
    }

    func test_load_afterAssignmentSaveFailure_restoresRetryWithoutRegrading() async {
        repository.mockQueue = [
            makeLessonQueueItem(
                assignmentID: 43,
                subjectID: 101,
                object: "radical",
                level: 1,
                meaning: "Ground"
            )
        ]
        repository.completeLessonFailuresRemaining = 1
        repository.completeLessonError = NSError(
            domain: "LessonSessionViewModelTests",
            code: -1009,
            userInfo: [NSLocalizedDescriptionKey: "The Internet connection appears to be offline."]
        )

        await sut.load()
        await sut.startQuiz()
        sut.userAnswer = "Ground"
        await sut.submitCurrentAnswer()
        await sut.continueAfterCorrectAnswer()

        let resumed = LessonSessionViewModel(
            repository: repository,
            studyMaterialRepository: studyMaterialRepository
        )
        await resumed.load()

        XCTAssertEqual(resumed.state, .quizzing)
        XCTAssertEqual(resumed.primaryQuizActionTitle, "Check Status")
        XCTAssertEqual(resumed.userAnswer, "Ground")
        XCTAssertEqual(
            resumed.feedback,
            .submissionFailed("The Internet connection appears to be offline.")
        )
        XCTAssertEqual(repository.attemptedLessonAssignmentIDs, [43])

        repository.lessonCompletionReconciliation = .confirmedStarted
        await resumed.retryPendingCompletion()

        XCTAssertEqual(resumed.state, .complete)
        XCTAssertEqual(repository.attemptedLessonAssignmentIDs, [43])
        XCTAssertEqual(repository.reconciledLessonAssignmentIDs, [43])
        XCTAssertTrue(repository.completedLessonAssignmentIDs.isEmpty)
    }

    func test_load_whenSavedQuizPromptsContainDuplicates_repairsPromptBeforeContinuing() async {
        repository.mockQueue = [
            LessonQueueItemSnapshot(
                assignmentID: 44,
                subject: SubjectSnapshot(
                    id: 102,
                    object: "kanji",
                    characters: "校",
                    slug: "school",
                    level: 1,
                    meanings: [MeaningSnapshot(meaning: "School", primary: true, acceptedAnswer: true)],
                    readings: [ReadingSnapshot(reading: "こう", primary: true, acceptedAnswer: true)]
                )
            )
        ]
        repository.lessonSession = LessonSessionSnapshot(
            remainingAssignmentIDs: [44],
            totalAssignmentCount: 1,
            phase: .quizzing,
            questionType: .meaning,
            quizPrompts: [
                LessonQuizPromptSnapshot(assignmentID: 44, questionType: .meaning),
                LessonQuizPromptSnapshot(assignmentID: 44, questionType: .meaning),
                LessonQuizPromptSnapshot(assignmentID: 44, questionType: .reading)
            ]
        )

        await sut.load()

        XCTAssertEqual(
            repository.lessonSession?.quizPrompts,
            [
                LessonQuizPromptSnapshot(assignmentID: 44, questionType: .meaning),
                LessonQuizPromptSnapshot(assignmentID: 44, questionType: .reading)
            ]
        )
        XCTAssertEqual(sut.quizProgressText, "Subject 1/1 • Meaning 1/2")

        sut.userAnswer = "School"
        await sut.submitCurrentAnswer()
        await sut.continueAfterCorrectAnswer()

        XCTAssertEqual(sut.questionLabel, "Reading")
        XCTAssertEqual(sut.quizProgressText, "Subject 1/1 • Reading 2/2")
        XCTAssertTrue(repository.completedLessonAssignmentIDs.isEmpty)
    }

    func test_load_whenDuplicateRepairLeavesConsumedMeaningPrompt_restoresCorrectFeedbackWithoutRepeatingMeaning() async {
        repository.mockQueue = [
            LessonQueueItemSnapshot(
                assignmentID: 44,
                subject: SubjectSnapshot(
                    id: 102,
                    object: "kanji",
                    characters: "校",
                    slug: "school",
                    level: 1,
                    meanings: [MeaningSnapshot(meaning: "School", primary: true, acceptedAnswer: true)],
                    readings: [ReadingSnapshot(reading: "こう", primary: true, acceptedAnswer: true)]
                )
            )
        ]
        repository.lessonSession = LessonSessionSnapshot(
            remainingAssignmentIDs: [44],
            totalAssignmentCount: 1,
            phase: .quizzing,
            questionType: .meaning,
            quizPrompts: [
                LessonQuizPromptSnapshot(assignmentID: 44, questionType: .meaning),
                LessonQuizPromptSnapshot(assignmentID: 44, questionType: .reading)
            ],
            gradedCorrectAnswer: LessonGradedCorrectAnswerSnapshot(
                assignmentID: 44,
                questionType: .meaning,
                submittedAnswer: "School",
                requiresAssignmentCompletion: false
            )
        )

        await sut.load()

        XCTAssertEqual(sut.feedback, .correct)
        XCTAssertEqual(sut.userAnswer, "School")
        XCTAssertTrue(sut.isAwaitingCorrectAdvance)
        XCTAssertEqual(
            repository.lessonSession?.quizPrompts,
            [LessonQuizPromptSnapshot(assignmentID: 44, questionType: .reading)]
        )

        await sut.continueAfterCorrectAnswer()

        XCTAssertEqual(sut.feedback, .none)
        XCTAssertEqual(sut.questionLabel, "Reading")
        XCTAssertEqual(sut.quizProgressText, "Subject 1/1 • Reading 2/2")
        XCTAssertTrue(repository.completedLessonAssignmentIDs.isEmpty)
    }

    func test_load_whenConsumedMeaningUsedAcceptedUserSynonym_restoresCorrectFeedback() async {
        repository.mockQueue = [
            LessonQueueItemSnapshot(
                assignmentID: 44,
                subject: SubjectSnapshot(
                    id: 102,
                    object: "kanji",
                    characters: "校",
                    slug: "school",
                    level: 1,
                    meanings: [MeaningSnapshot(meaning: "School", primary: true, acceptedAnswer: true)],
                    readings: [ReadingSnapshot(reading: "こう", primary: true, acceptedAnswer: true)]
                )
            )
        ]
        studyMaterialRepository.materialsBySubjectID[102] = StudyMaterialSnapshot(
            subjectID: 102,
            meaningNote: nil,
            readingNote: nil,
            meaningSynonyms: ["Academy"],
            updatedAt: Date()
        )
        repository.lessonSession = LessonSessionSnapshot(
            remainingAssignmentIDs: [44],
            totalAssignmentCount: 1,
            phase: .quizzing,
            questionType: .meaning,
            quizPrompts: [
                LessonQuizPromptSnapshot(assignmentID: 44, questionType: .meaning),
                LessonQuizPromptSnapshot(assignmentID: 44, questionType: .reading)
            ],
            gradedCorrectAnswer: LessonGradedCorrectAnswerSnapshot(
                assignmentID: 44,
                questionType: .meaning,
                submittedAnswer: "Academy",
                requiresAssignmentCompletion: false
            )
        )

        await sut.load()

        XCTAssertEqual(sut.feedback, .correct)
        XCTAssertEqual(sut.userAnswer, "Academy")
        XCTAssertTrue(sut.isAwaitingCorrectAdvance)
        XCTAssertEqual(studyMaterialRepository.fetchedSubjectIDs, [102])
        XCTAssertEqual(
            repository.lessonSession?.quizPrompts,
            [LessonQuizPromptSnapshot(assignmentID: 44, questionType: .reading)]
        )
    }

    func test_load_whenStudyMaterialRefreshFails_doesNotConsumeMeaningUsingStaleSynonym() async {
        repository.mockQueue = [
            LessonQueueItemSnapshot(
                assignmentID: 44,
                subject: SubjectSnapshot(
                    id: 102,
                    object: "kanji",
                    characters: "校",
                    slug: "school",
                    level: 1,
                    meanings: [MeaningSnapshot(meaning: "School", primary: true, acceptedAnswer: true)],
                    readings: [ReadingSnapshot(reading: "こう", primary: true, acceptedAnswer: true)]
                )
            )
        ]
        studyMaterialRepository.materialsBySubjectID[102] = StudyMaterialSnapshot(
            subjectID: 102,
            meaningNote: nil,
            readingNote: nil,
            meaningSynonyms: ["Academy"],
            updatedAt: Date()
        )
        await sut.load()
        XCTAssertEqual(sut.studyMaterial?.meaningSynonyms, ["Academy"])

        repository.lessonSession = LessonSessionSnapshot(
            remainingAssignmentIDs: [44],
            totalAssignmentCount: 1,
            phase: .quizzing,
            questionType: .meaning,
            quizPrompts: [
                LessonQuizPromptSnapshot(assignmentID: 44, questionType: .meaning),
                LessonQuizPromptSnapshot(assignmentID: 44, questionType: .reading)
            ],
            gradedCorrectAnswer: LessonGradedCorrectAnswerSnapshot(
                assignmentID: 44,
                questionType: .meaning,
                submittedAnswer: "Academy",
                requiresAssignmentCompletion: false
            )
        )
        studyMaterialRepository.error = NetworkError.noConnection

        await sut.load()

        XCTAssertNil(sut.studyMaterial)
        XCTAssertEqual(sut.feedback, .none)
        XCTAssertEqual(sut.questionLabel, "Meaning")
        XCTAssertEqual(
            repository.lessonSession?.quizPrompts?.first,
            LessonQuizPromptSnapshot(assignmentID: 44, questionType: .meaning)
        )
    }

    func test_load_whenConsumedMeaningGradeIsUntrustworthy_keepsMeaningPrompt() async {
        repository.mockQueue = [
            LessonQueueItemSnapshot(
                assignmentID: 44,
                subject: SubjectSnapshot(
                    id: 102,
                    object: "kanji",
                    characters: "校",
                    slug: "school",
                    level: 1,
                    meanings: [MeaningSnapshot(meaning: "School", primary: true, acceptedAnswer: true)],
                    readings: [ReadingSnapshot(reading: "こう", primary: true, acceptedAnswer: true)]
                )
            )
        ]
        let scenarios: [(name: String, answer: String, draft: String?, error: String?)] = [
            ("invalid answer", "wrong", nil, nil),
            ("conflicting draft", "School", "unfinished", nil),
            ("conflicting error", "School", nil, "No internet connection.")
        ]

        for scenario in scenarios {
            repository.lessonSession = LessonSessionSnapshot(
                remainingAssignmentIDs: [44],
                totalAssignmentCount: 1,
                phase: .quizzing,
                questionType: .meaning,
                quizPrompts: [
                    LessonQuizPromptSnapshot(assignmentID: 44, questionType: .meaning),
                    LessonQuizPromptSnapshot(assignmentID: 44, questionType: .reading)
                ],
                draftAnswer: scenario.draft,
                submissionErrorMessage: scenario.error,
                gradedCorrectAnswer: LessonGradedCorrectAnswerSnapshot(
                    assignmentID: 44,
                    questionType: .meaning,
                    submittedAnswer: scenario.answer,
                    requiresAssignmentCompletion: false
                )
            )

            await sut.load()

            XCTAssertEqual(sut.questionLabel, "Meaning", scenario.name)
            XCTAssertEqual(
                repository.lessonSession?.quizPrompts?.first,
                LessonQuizPromptSnapshot(assignmentID: 44, questionType: .meaning),
                scenario.name
            )
        }
    }

    func test_load_whenConsumedMeaningReadingIsNonadjacent_keepsMeaningPrompt() async {
        repository.mockQueue = [
            LessonQueueItemSnapshot(
                assignmentID: 44,
                subject: SubjectSnapshot(
                    id: 102,
                    object: "kanji",
                    characters: "校",
                    slug: "school",
                    level: 1,
                    meanings: [MeaningSnapshot(meaning: "School", primary: true, acceptedAnswer: true)],
                    readings: [ReadingSnapshot(reading: "こう", primary: true, acceptedAnswer: true)]
                )
            ),
            LessonQueueItemSnapshot(
                assignmentID: 45,
                subject: SubjectSnapshot(
                    id: 103,
                    object: "vocabulary",
                    characters: "学校",
                    slug: "school",
                    level: 1,
                    meanings: [MeaningSnapshot(meaning: "School", primary: true, acceptedAnswer: true)],
                    readings: [ReadingSnapshot(reading: "がっこう", primary: true, acceptedAnswer: true)]
                )
            )
        ]
        repository.lessonSession = LessonSessionSnapshot(
            remainingAssignmentIDs: [44, 45],
            totalAssignmentCount: 2,
            phase: .quizzing,
            questionType: .meaning,
            quizPrompts: [
                LessonQuizPromptSnapshot(assignmentID: 44, questionType: .meaning),
                LessonQuizPromptSnapshot(assignmentID: 45, questionType: .meaning),
                LessonQuizPromptSnapshot(assignmentID: 44, questionType: .reading),
                LessonQuizPromptSnapshot(assignmentID: 45, questionType: .reading)
            ],
            gradedCorrectAnswer: LessonGradedCorrectAnswerSnapshot(
                assignmentID: 44,
                questionType: .meaning,
                submittedAnswer: "School",
                requiresAssignmentCompletion: false
            )
        )

        await sut.load()

        XCTAssertEqual(sut.questionLabel, "Meaning")
        XCTAssertEqual(sut.currentSubject?.id, 102)
        XCTAssertEqual(
            repository.lessonSession?.quizPrompts?.first,
            LessonQuizPromptSnapshot(assignmentID: 44, questionType: .meaning)
        )
    }

    func test_load_afterDeferredIncorrectPrompt_restoresRequeueOrder() async {
        repository.mockQueue = [
            LessonQueueItemSnapshot(
                assignmentID: 44,
                subject: SubjectSnapshot(
                    id: 102,
                    object: "kanji",
                    characters: "校",
                    slug: "school",
                    level: 1,
                    meanings: [MeaningSnapshot(meaning: "School", primary: true, acceptedAnswer: true)],
                    readings: [ReadingSnapshot(reading: "こう", primary: true, acceptedAnswer: true)]
                )
            ),
            makeLessonQueueItem(
                assignmentID: 45,
                subjectID: 103,
                object: "radical",
                level: 1,
                meaning: "Ground"
            )
        ]

        await sut.load()
        await sut.showNextStudySubject()
        await sut.startQuiz()
        sut.userAnswer = "academy"
        await sut.submitCurrentAnswer()
        await sut.continueAfterIncorrectAnswer()

        let resumed = LessonSessionViewModel(
            repository: repository,
            studyMaterialRepository: studyMaterialRepository
        )
        await resumed.load()

        XCTAssertEqual(resumed.state, .quizzing)
        XCTAssertEqual(resumed.currentSubject?.id, 103)
        XCTAssertEqual(resumed.questionLabel, "Radical Name")

        resumed.userAnswer = "Ground"
        await resumed.submitCurrentAnswer()
        await resumed.continueAfterCorrectAnswer()

        XCTAssertEqual(resumed.currentSubject?.id, 102)
        XCTAssertEqual(resumed.questionLabel, "Meaning")
        XCTAssertEqual(repository.completedLessonAssignmentIDs, [45])
    }

    func test_load_afterHighWorkloadIncorrectFeedback_preservesProgressThroughRestoredRequeue() async {
        repository.mockQueue = [
            LessonQueueItemSnapshot(
                assignmentID: 44,
                subject: SubjectSnapshot(
                    id: 102,
                    object: "kanji",
                    characters: "校",
                    slug: "school",
                    level: 1,
                    meanings: [MeaningSnapshot(meaning: "School", primary: true, acceptedAnswer: true)],
                    readings: [ReadingSnapshot(reading: "こう", primary: true, acceptedAnswer: true)]
                )
            ),
            makeLessonQueueItem(
                assignmentID: 45,
                subjectID: 103,
                object: "radical",
                level: 1,
                meaning: "Ground"
            ),
            makeLessonQueueItem(
                assignmentID: 46,
                subjectID: 104,
                object: "radical",
                level: 1,
                meaning: "Two"
            ),
            makeLessonQueueItem(
                assignmentID: 47,
                subjectID: 105,
                object: "radical",
                level: 1,
                meaning: "Three"
            ),
            makeLessonQueueItem(
                assignmentID: 48,
                subjectID: 106,
                object: "radical",
                level: 1,
                meaning: "Four"
            )
        ]

        await sut.load()
        for _ in 1..<repository.mockQueue.count {
            await sut.showNextStudySubject()
        }
        await sut.startQuiz()

        XCTAssertEqual(sut.quizProgressText, "Subject 1/5 • Meaning 1/2")
        sut.userAnswer = "academy"
        await sut.submitCurrentAnswer()

        XCTAssertEqual(sut.feedback, .incorrect("School"))
        XCTAssertEqual(sut.quizProgressText, "Subject 1/5 • Meaning 1/2")

        let feedbackResumed = LessonSessionViewModel(
            repository: repository,
            studyMaterialRepository: studyMaterialRepository
        )
        await feedbackResumed.load()

        XCTAssertEqual(feedbackResumed.feedback, .incorrect("School"))
        XCTAssertEqual(feedbackResumed.userAnswer, "academy")
        XCTAssertEqual(feedbackResumed.quizProgressText, "Subject 1/5 • Meaning 1/2")

        await feedbackResumed.continueAfterIncorrectAnswer()

        let requeueResumed = LessonSessionViewModel(
            repository: repository,
            studyMaterialRepository: studyMaterialRepository
        )
        await requeueResumed.load()

        let interveningSubjects: [(id: Int, answer: String, progress: String)] = [
            (103, "Ground", "Subject 1/5 • Radical Name 1/1"),
            (104, "Two", "Subject 2/5 • Radical Name 1/1"),
            (105, "Three", "Subject 3/5 • Radical Name 1/1"),
            (106, "Four", "Subject 4/5 • Radical Name 1/1")
        ]
        for subject in interveningSubjects {
            XCTAssertEqual(requeueResumed.currentSubject?.id, subject.id)
            XCTAssertEqual(requeueResumed.quizProgressText, subject.progress)
            requeueResumed.userAnswer = subject.answer
            await requeueResumed.submitCurrentAnswer()
            XCTAssertEqual(requeueResumed.quizProgressText, subject.progress)
            await requeueResumed.continueAfterCorrectAnswer()
        }

        XCTAssertEqual(requeueResumed.currentSubject?.id, 102)
        XCTAssertEqual(requeueResumed.quizProgressText, "Subject 5/5 • Meaning 1/2")
        XCTAssertEqual(repository.completedLessonAssignmentIDs, [45, 46, 47, 48])

        requeueResumed.userAnswer = "School"
        await requeueResumed.submitCurrentAnswer()
        XCTAssertEqual(requeueResumed.quizProgressText, "Subject 5/5 • Meaning 1/2")

        let pairedFeedbackResumed = LessonSessionViewModel(
            repository: repository,
            studyMaterialRepository: studyMaterialRepository
        )
        await pairedFeedbackResumed.load()

        XCTAssertEqual(pairedFeedbackResumed.feedback, .correct)
        XCTAssertEqual(pairedFeedbackResumed.userAnswer, "School")
        XCTAssertEqual(pairedFeedbackResumed.quizProgressText, "Subject 5/5 • Meaning 1/2")

        await pairedFeedbackResumed.continueAfterCorrectAnswer()

        XCTAssertEqual(pairedFeedbackResumed.feedback, .none)
        XCTAssertEqual(pairedFeedbackResumed.userAnswer, "")
        XCTAssertEqual(pairedFeedbackResumed.quizProgressText, "Subject 5/5 • Reading 2/2")
        XCTAssertEqual(repository.completedLessonAssignmentIDs, [45, 46, 47, 48])
    }

    func test_load_whenStudyingRestoresCurrentSubject() async {
        repository.lessonSession = LessonSessionSnapshot(
            remainingAssignmentIDs: [45, 46],
            totalAssignmentCount: 2,
            phase: .studying,
            questionType: .meaning,
            currentStudyAssignmentID: 46
        )
        repository.mockQueue = [
            LessonQueueItemSnapshot(
                assignmentID: 45,
                subject: SubjectSnapshot(
                    id: 103,
                    object: "radical",
                    characters: "一",
                    slug: "ground",
                    level: 1,
                    meanings: [MeaningSnapshot(meaning: "Ground", primary: true, acceptedAnswer: true)],
                    readings: []
                )
            ),
            LessonQueueItemSnapshot(
                assignmentID: 46,
                subject: SubjectSnapshot(
                    id: 104,
                    object: "radical",
                    characters: "二",
                    slug: "two",
                    level: 1,
                    meanings: [MeaningSnapshot(meaning: "Two", primary: true, acceptedAnswer: true)],
                    readings: []
                )
            )
        ]

        await sut.load()

        XCTAssertEqual(sut.state, .studying)
        XCTAssertEqual(sut.currentSubject?.id, 104)
        XCTAssertEqual(sut.progressText, "2/2")
    }

    func test_quizFlow_whenBatchHasMultipleSubjects_keepsQuizzingUntilBatchCompletes() async {
        repository.mockQueue = [
            LessonQueueItemSnapshot(
                assignmentID: 47,
                subject: SubjectSnapshot(
                    id: 105,
                    object: "radical",
                    characters: "一",
                    slug: "ground",
                    level: 1,
                    meanings: [MeaningSnapshot(meaning: "Ground", primary: true, acceptedAnswer: true)],
                    readings: []
                )
            ),
            LessonQueueItemSnapshot(
                assignmentID: 48,
                subject: SubjectSnapshot(
                    id: 106,
                    object: "radical",
                    characters: "二",
                    slug: "two",
                    level: 1,
                    meanings: [MeaningSnapshot(meaning: "Two", primary: true, acceptedAnswer: true)],
                    readings: []
                )
            )
        ]

        await sut.load()
        await sut.showNextStudySubject()
        await sut.startQuiz()
        XCTAssertEqual(sut.questionLabel, "Radical Name")
        XCTAssertEqual(sut.questionPlaceholder, "Type the name")
        XCTAssertEqual(sut.quizProgressText, "Subject 1/2 • Radical Name 1/1")
        XCTAssertEqual(sut.quizQuestionProgressText, "1/1")

        sut.userAnswer = "Ground"
        await sut.submitCurrentAnswer()
        XCTAssertEqual(sut.questionLabel, "Radical Name")
        XCTAssertEqual(sut.quizProgressText, "Subject 1/2 • Radical Name 1/1")
        await sut.continueAfterCorrectAnswer()

        XCTAssertEqual(sut.state, .quizzing)
        XCTAssertEqual(sut.currentSubject?.id, 106)
        XCTAssertEqual(sut.progressText, "2/2")
        XCTAssertEqual(sut.questionLabel, "Radical Name")
        XCTAssertEqual(sut.questionPlaceholder, "Type the name")
        XCTAssertEqual(sut.quizProgressText, "Subject 2/2 • Radical Name 1/1")

        sut.userAnswer = "Two"
        await sut.submitCurrentAnswer()
        await sut.continueAfterCorrectAnswer()

        XCTAssertEqual(sut.state, .complete)
        XCTAssertEqual(repository.completedLessonAssignmentIDs, [47, 48])
    }

    func test_load_whenLegacyQuizCurrentAssignmentDisappears_restartsSurvivorStudySafely() async {
        repository.lessonSession = LessonSessionSnapshot(
            remainingAssignmentIDs: [45, 46],
            totalAssignmentCount: 2,
            phase: .quizzing,
            questionType: .reading
        )
        repository.mockQueue = [
            LessonQueueItemSnapshot(
                assignmentID: 46,
                subject: SubjectSnapshot(
                    id: 104,
                    object: "radical",
                    characters: "一",
                    slug: "ground",
                    level: 1,
                    meanings: [MeaningSnapshot(meaning: "Ground", primary: true, acceptedAnswer: true)],
                    readings: []
                )
            )
        ]

        await sut.load()

        XCTAssertEqual(sut.state, .studying)
        XCTAssertEqual(sut.currentSubject?.id, 104)
        XCTAssertEqual(sut.questionLabel, "Radical Name")
        XCTAssertEqual(sut.progressText, "2/2")
        XCTAssertEqual(repository.lessonSession?.remainingAssignmentIDs, [46])
        XCTAssertEqual(repository.lessonSession?.phase, .studying)
        XCTAssertEqual(repository.lessonSession?.currentStudyAssignmentID, 46)
        XCTAssertNil(repository.lessonSession?.quizPrompts)
        XCTAssertTrue(repository.attemptedLessonAssignmentIDs.isEmpty)
    }

    func test_completeLesson_clearsPersistedSession() async {
        repository.mockQueue = [
            LessonQueueItemSnapshot(
                assignmentID: 46,
                subject: SubjectSnapshot(
                    id: 104,
                    object: "radical",
                    characters: "一",
                    slug: "ground",
                    level: 1,
                    meanings: [MeaningSnapshot(meaning: "Ground", primary: true, acceptedAnswer: true)],
                    readings: []
                )
            )
        ]

        await sut.load()
        await sut.startQuiz()
        sut.userAnswer = "Ground"
        await sut.submitCurrentAnswer()
        await sut.continueAfterCorrectAnswer()

        XCTAssertEqual(sut.state, .complete)
        XCTAssertNil(repository.lessonSession)
    }

    func test_startPickedLessons_whenVocabularySaveFails_retryRestoresSelectedContentAndDurableQueue() async throws {
        let runID = "lesson-picker-save-recovery-\(UUID().uuidString)"
        let suiteName = "WaniKani.Fixtures.Account.\(runID)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let initialRoot = UITestDashboardFixture.makeContainer(
            for: .activeMidLevel,
            fixtureScenario: .activeMidLevel,
            fixtureRunID: runID,
            arguments: []
        )
        let initial = initialRoot.makeLessonsViewModel()
        await initial.load()
        let original = try await initialRoot.makeFixtureLessonSessionRepository().loadPersistedLessonSession()
        XCTAssertEqual(original?.remainingAssignmentIDs, [42, 43, 44])
        XCTAssertEqual(initial.currentSubject?.id, 100)

        let arguments = ["-FixtureLessonPersistenceState", "writeFailsOnce"]
        let failingRoot = UITestDashboardFixture.makeContainer(
            for: .activeMidLevel,
            fixtureScenario: .activeMidLevel,
            fixtureRunID: runID,
            arguments: arguments
        )
        let viewModel = failingRoot.makeLessonsViewModel()
        await viewModel.load()
        XCTAssertEqual(viewModel.state, .studying)
        XCTAssertTrue(failingRoot.isolation.snapshot().records.filter { $0.kind == .lessonSessionSave }.isEmpty,
                      "Restoring unchanged study must leave the fail-once write for picker start.")
        await viewModel.loadLessonPicker()
        viewModel.toggleLessonSelection(44)
        let shouldDismissPicker = await viewModel.startPickedLessons()

        XCTAssertTrue(shouldDismissPicker, "The underlying save-recovery screen must remain reachable.")
        guard case .failed = viewModel.state,
              case .retryWrite = viewModel.sessionPersistenceRecovery else {
            return XCTFail("Expected picker selection to stop at explicit save recovery.")
        }
        XCTAssertNil(viewModel.currentSubject, "No study subject is presented during save recovery.")
        let afterFailure = try await failingRoot.makeFixtureLessonSessionRepository().loadPersistedLessonSession()
        XCTAssertEqual(afterFailure, original, "Failed replacement must preserve the original durable queue.")

        await viewModel.recoverSessionPersistence()

        XCTAssertEqual(viewModel.state, .studying)
        XCTAssertNil(viewModel.sessionPersistenceRecovery)
        XCTAssertEqual(viewModel.currentSubject?.id, 102)
        XCTAssertEqual(viewModel.studyMaterial?.subjectID, 102)
        XCTAssertEqual(viewModel.relatedComponentsState.status, .loaded)
        XCTAssertEqual(viewModel.relatedComponents.map(\.id), [204, 101])
        XCTAssertEqual(viewModel.usagePatterns.map(\.name), ["学校で〜", "学校の〜", "学校に〜"])
        XCTAssertEqual(viewModel.selectedUsagePattern?.name, "学校で〜")
        let saved = try await failingRoot.makeFixtureLessonSessionRepository().loadPersistedLessonSession()
        XCTAssertEqual(saved?.remainingAssignmentIDs, [44])
        XCTAssertEqual(saved?.currentStudyAssignmentID, 44)
        let writes = failingRoot.isolation.snapshot().records.filter { $0.kind == .lessonSessionSave }
        XCTAssertEqual(writes.map(\.result), [.failed("replacementFailed"), .succeeded])
        XCTAssertEqual(writes.first?.payload, writes.last?.payload)

        let restoredRoot = UITestDashboardFixture.makeContainer(
            for: .activeMidLevel,
            fixtureScenario: .activeMidLevel,
            fixtureRunID: runID,
            arguments: arguments
        )
        let restored = restoredRoot.makeLessonsViewModel()
        await restored.load()
        XCTAssertEqual(restored.state, .studying)
        XCTAssertEqual(restored.currentSubject?.id, 102)
        XCTAssertEqual(restored.relatedComponents.map(\.id), [204, 101])
        XCTAssertEqual(restored.usagePatterns, viewModel.usagePatterns)
        let afterReconstruction = try await restoredRoot.makeFixtureLessonSessionRepository().loadPersistedLessonSession()
        XCTAssertEqual(afterReconstruction, saved)
        for root in [initialRoot, failingRoot, restoredRoot] {
            XCTAssertTrue(root.isolation.snapshot().records.filter { $0.kind == .lessonCompletion }.isEmpty)
            XCTAssertTrue(root.isolation.snapshot().externalRequests.isEmpty)
        }
    }

    func test_persistSession_whenFirstWriteFails_blocksAndRetriesExactSnapshot() async {
        let queue = [
            makeLessonQueueItem(
                assignmentID: 46,
                subjectID: 104,
                object: "radical",
                level: 1,
                meaning: "Ground"
            )
        ]
        let controlledRepository = FailsFirstLessonSessionWriteRepository(queue: queue)
        let viewModel = LessonSessionViewModel(
            repository: controlledRepository,
            studyMaterialRepository: studyMaterialRepository
        )

        await viewModel.load()

        guard case .retryWrite = viewModel.sessionPersistenceRecovery else {
            return XCTFail("Expected an explicit retry recovery")
        }
        guard case .failed = viewModel.state else {
            return XCTFail("Expected interaction to stop after the failed write")
        }
        let initialAttempts = await controlledRepository.attemptedSnapshots()
        let firstAttempt = initialAttempts.first

        await viewModel.recoverSessionPersistence()

        XCTAssertEqual(viewModel.state, .studying)
        XCTAssertNil(viewModel.sessionPersistenceRecovery)
        let attempts = await controlledRepository.attemptedSnapshots()
        XCTAssertEqual(attempts.count, 2)
        XCTAssertEqual(attempts.first, attempts.last)
        let persistedSnapshot = await controlledRepository.persistedSnapshot()
        XCTAssertEqual(persistedSnapshot, firstAttempt)
    }

    func test_completeLesson_whenIntentWriteFails_retriesExactSnapshotBeforeSingleMutation() async {
        let queue = [
            makeLessonQueueItem(
                assignmentID: 46,
                subjectID: 104,
                object: "radical",
                level: 1,
                meaning: "Ground"
            )
        ]
        let controlledRepository = FailsFirstLessonCompletionIntentWriteRepository(queue: queue)
        let viewModel = LessonSessionViewModel(
            repository: controlledRepository,
            studyMaterialRepository: studyMaterialRepository
        )

        await viewModel.load()
        await viewModel.startQuiz()
        viewModel.userAnswer = "Ground"
        await viewModel.submitCurrentAnswer()
        await viewModel.continueAfterCorrectAnswer()

        guard case .retryWrite = viewModel.sessionPersistenceRecovery else {
            return XCTFail("Expected completion to stop at the failed durable intent write")
        }
        let completionAttemptsBeforeRecovery = await controlledRepository.completionAttemptCount()
        XCTAssertEqual(completionAttemptsBeforeRecovery, 0)
        let failedIntent = await controlledRepository.failedCompletionIntentSnapshot()
        XCTAssertEqual(failedIntent?.pendingCompletionAssignmentID, 46)
        XCTAssertEqual(failedIntent?.completionIntentState, .unknown)

        await viewModel.recoverSessionPersistence()

        let completionAttemptsAfterRecovery = await controlledRepository.completionAttemptCount()
        XCTAssertEqual(completionAttemptsAfterRecovery, 1)
        let intentAttempts = await controlledRepository.completionIntentAttempts()
        guard let failedIntent else {
            return XCTFail("Expected the failed completion intent snapshot")
        }
        XCTAssertEqual(intentAttempts, [failedIntent, failedIntent])
        XCTAssertEqual(viewModel.state, .complete)
        XCTAssertNil(viewModel.sessionPersistenceRecovery)
    }

    func test_load_whenPersistenceIsQuarantined_resetsExplicitlyBeforeCreatingReplacement() async {
        let queue = [
            makeLessonQueueItem(
                assignmentID: 46,
                subjectID: 104,
                object: "radical",
                level: 1,
                meaning: "Ground"
            )
        ]
        let controlledRepository = QuarantinedLessonSessionRepository(queue: queue)
        let viewModel = LessonSessionViewModel(
            repository: controlledRepository,
            studyMaterialRepository: studyMaterialRepository
        )

        await viewModel.load()

        guard case .resetQuarantine = viewModel.sessionPersistenceRecovery else {
            return XCTFail("Expected explicit quarantine reset recovery")
        }
        let resetCountBeforeRecovery = await controlledRepository.resetCount()
        let persistCountBeforeRecovery = await controlledRepository.persistCount()
        XCTAssertEqual(resetCountBeforeRecovery, 0)
        XCTAssertEqual(persistCountBeforeRecovery, 0)

        await viewModel.recoverSessionPersistence()

        XCTAssertEqual(viewModel.state, .studying)
        XCTAssertNil(viewModel.sessionPersistenceRecovery)
        let resetCountAfterRecovery = await controlledRepository.resetCount()
        let persistCountAfterRecovery = await controlledRepository.persistCount()
        XCTAssertEqual(resetCountAfterRecovery, 1)
        XCTAssertEqual(persistCountAfterRecovery, 1)
    }

    func test_persistSession_whenOlderDelayedWriteFails_publishesNewestQueuedSnapshotForRetry() async {
        let queue = [
            makeLessonQueueItem(
                assignmentID: 46,
                subjectID: 104,
                object: "radical",
                level: 1,
                meaning: "Ground"
            )
        ]
        let initialSession = LessonSessionSnapshot(
            remainingAssignmentIDs: [46],
            totalAssignmentCount: 1,
            phase: .studying,
            questionType: .meaning,
            currentStudyAssignmentID: 46
        )
        let controlledRepository = DelayedFailingFirstLessonSessionPersistenceRepository(
            queue: queue,
            session: initialSession
        )
        let viewModel = LessonSessionViewModel(
            repository: controlledRepository,
            studyMaterialRepository: studyMaterialRepository
        )
        await viewModel.load()

        let olderTransition = Task { @MainActor in
            await viewModel.startQuiz()
        }
        await controlledRepository.waitForFirstPersistAttempt()
        viewModel.userAnswer = "newest draft"
        let newerDraft = Task { @MainActor in
            await viewModel.persistDraftAnswer()
        }
        await Task.yield()
        await controlledRepository.releaseFirstPersistWithFailure()
        _ = await olderTransition.value
        await newerDraft.value

        guard case .retryWrite = viewModel.sessionPersistenceRecovery else {
            return XCTFail("Expected only the newest queued generation to publish recovery")
        }
        await viewModel.recoverSessionPersistence()

        let persisted = await controlledRepository.persistedSnapshot()
        XCTAssertEqual(persisted?.draftAnswer, "newest draft")
        XCTAssertEqual(viewModel.state, .quizzing)
        XCTAssertNil(viewModel.sessionPersistenceRecovery)
    }

    func test_load_whenEmptyQueueClearFails_retryReloadsAndReachesEmptyState() async {
        let controlledRepository = FailsFirstLessonSessionClearRepository()
        let viewModel = LessonSessionViewModel(
            repository: controlledRepository,
            studyMaterialRepository: studyMaterialRepository
        )

        await viewModel.load()

        guard case .retryWrite = viewModel.sessionPersistenceRecovery else {
            return XCTFail("Expected an explicit clear retry")
        }
        await viewModel.recoverSessionPersistence()

        XCTAssertEqual(viewModel.state, .empty)
        XCTAssertNil(viewModel.sessionPersistenceRecovery)
        let clearAttempts = await controlledRepository.clearAttemptCount()
        XCTAssertEqual(clearAttempts, 3)
    }

    private func makeLessonQueueItem(
        assignmentID: Int,
        subjectID: Int,
        object: String,
        level: Int,
        meaning: String,
        readings: [ReadingSnapshot] = [],
        lessonPosition: Int? = nil
    ) -> LessonQueueItemSnapshot {
        LessonQueueItemSnapshot(
            assignmentID: assignmentID,
            subject: SubjectSnapshot(
                id: subjectID,
                object: object,
                characters: meaning,
                slug: meaning.lowercased(),
                level: level,
                lessonPosition: lessonPosition,
                meanings: [MeaningSnapshot(meaning: meaning, primary: true, acceptedAnswer: true)],
                readings: readings
            )
        )
    }

    private func makeVocabularySubject(
        id: Int,
        contextSentences: [ContextSentence] = [],
        partsOfSpeech: [String] = []
    ) -> SubjectSnapshot {
        SubjectSnapshot(
            id: id,
            object: "vocabulary",
            characters: "学校",
            slug: "school",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "School", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "がっこう", primary: true, acceptedAnswer: true)],
            contextSentences: contextSentences,
            partsOfSpeech: partsOfSpeech
        )
    }

    private func makeRelationshipQueueItem(
        assignmentID: Int,
        subjectID: Int,
        componentIDs: [Int],
        exampleIDs: [Int]
    ) -> LessonQueueItemSnapshot {
        LessonQueueItemSnapshot(
            assignmentID: assignmentID,
            subject: SubjectSnapshot(
                id: subjectID,
                object: "kanji",
                characters: "校",
                slug: "school",
                level: 1,
                meanings: [MeaningSnapshot(meaning: "School", primary: true, acceptedAnswer: true)],
                readings: [],
                componentSubjectIDs: componentIDs,
                amalgamationSubjectIDs: exampleIDs
            )
        )
    }

    private func makeRelatedSubject(
        id: Int,
        object: String,
        characters: String
    ) -> SubjectSnapshot {
        SubjectSnapshot(
            id: id,
            object: object,
            characters: characters,
            slug: "related-\(id)",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "Related \(id)", primary: true, acceptedAnswer: true)],
            readings: []
        )
    }

    private func makePronunciationAudio(
        name: String,
        gender: String,
        actorID: Int,
        sourceID: Int,
        description: String = "Fixture voice",
        contentType: String = "audio/wav",
        url: String
    ) -> PronunciationAudio {
        PronunciationAudio(
            url: url,
            contentType: contentType,
            metadata: AudioMetadata(
                gender: gender,
                sourceID: sourceID,
                pronunciation: "がっこう",
                voiceActorID: actorID,
                voiceActorName: name,
                voiceDescription: description
            )
        )
    }
}

private final class LessonQueueTestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Date

    init(now: Date) {
        value = now
    }

    func read() -> Date {
        lock.lock()
        defer { lock.unlock() }
        return value
    }

    func set(_ date: Date) {
        lock.lock()
        value = date
        lock.unlock()
    }
}

private actor StaleLessonQueueRepository: LessonSessionRepositoryProtocol {
    private let firstQueue: [LessonQueueItemSnapshot]
    private let secondQueue: [LessonQueueItemSnapshot]
    private(set) var savedPositions: [Int?] = []
    private var requestCount = 0
    private var firstRequestContinuation: CheckedContinuation<Void, Never>?
    private var firstRequestWaiters: [CheckedContinuation<Void, Never>] = []

    init(
        firstQueue: [LessonQueueItemSnapshot],
        secondQueue: [LessonQueueItemSnapshot]
    ) {
        self.firstQueue = firstQueue
        self.secondQueue = secondQueue
    }

    func fetchLessonQueue() async throws -> [LessonQueueItemSnapshot] {
        requestCount += 1
        guard requestCount == 1 else { return secondQueue }
        firstRequestWaiters.forEach { $0.resume() }
        firstRequestWaiters.removeAll()
        await withCheckedContinuation { continuation in
            firstRequestContinuation = continuation
        }
        return firstQueue
    }

    func fetchAvailableLessonQueue() async throws -> [LessonQueueItemSnapshot] {
        secondQueue
    }

    func fetchRelatedSubjects(ids _: [Int]) async throws -> [SubjectSnapshot] { [] }
    func completeLesson(assignmentID _: Int, startedAt _: Date) async throws {}
    func fetchLessonSession() async -> LessonSessionSnapshot? { nil }
    func saveLessonSession(_ session: LessonSessionSnapshot) async {
        savedPositions.append(session.currentStudyAssignmentID)
    }
    func clearLessonSession() async {}

    func fetchStudySettings() async -> StudySettingsSnapshot {
        StudySettingsSnapshot(
            autoplayAudio: false,
            lessonBatchSize: 5,
            undoButtonEnabled: true,
            lastSyncDate: nil
        )
    }

    func waitForFirstRequest() async {
        guard requestCount == 0 else { return }
        await withCheckedContinuation { continuation in
            firstRequestWaiters.append(continuation)
        }
    }

    func resolveFirstRequest() {
        firstRequestContinuation?.resume()
        firstRequestContinuation = nil
    }
}

private actor ControlledLessonPickerRepository: LessonSessionRepositoryProtocol {
    private let queue: [LessonQueueItemSnapshot]
    private var requestCount = 0
    private var requests: [Int: CheckedContinuation<[LessonQueueItemSnapshot], Error>] = [:]
    private var waiters: [(Int, CheckedContinuation<Void, Never>)] = []
    private(set) var session: LessonSessionSnapshot?
    private(set) var saveCount = 0
    private(set) var startedAssignmentIDs: [Int] = []

    init(queue: [LessonQueueItemSnapshot]) { self.queue = queue }
    func fetchLessonQueue() async throws -> [LessonQueueItemSnapshot] { queue }
    func fetchAvailableLessonQueue() async throws -> [LessonQueueItemSnapshot] {
        requestCount += 1
        if requestCount == 1 { return queue }
        let requestID = requestCount
        // Deliberately return even after caller cancellation, as an uncancellable cache read may.
        return try await withCheckedThrowingContinuation { continuation in
            requests[requestID] = continuation
            let ready = waiters.filter { $0.0 <= requestID }
            waiters.removeAll { $0.0 <= requestID }
            ready.forEach { $0.1.resume() }
        }
    }
    func waitForPickerRequest(_ requestID: Int) async {
        guard requestCount < requestID else { return }
        await withCheckedContinuation { waiters.append((requestID, $0)) }
    }
    func resolvePickerRequest(_ requestID: Int, with result: Result<[LessonQueueItemSnapshot], Error>) {
        requests.removeValue(forKey: requestID)?.resume(with: result)
    }
    func fetchRelatedSubjects(ids _: [Int]) async throws -> [SubjectSnapshot] { [] }
    func completeLesson(assignmentID: Int, startedAt _: Date) async throws {
        startedAssignmentIDs.append(assignmentID)
    }
    func fetchLessonSession() async -> LessonSessionSnapshot? { session }
    func saveLessonSession(_ session: LessonSessionSnapshot) async {
        self.session = session
        saveCount += 1
    }
    func clearLessonSession() async { session = nil }
    func fetchStudySettings() async -> StudySettingsSnapshot {
        StudySettingsSnapshot(autoplayAudio: false, lessonBatchSize: 3, undoButtonEnabled: true, lastSyncDate: nil)
    }
}

private actor FailsFirstLessonSessionWriteRepository: LessonSessionRepositoryProtocol {
    private let queue: [LessonQueueItemSnapshot]
    private var attempts: [LessonSessionSnapshot] = []
    private var session: LessonSessionSnapshot?

    init(queue: [LessonQueueItemSnapshot]) {
        self.queue = queue
    }

    func fetchLessonQueue() async throws -> [LessonQueueItemSnapshot] { queue }
    func fetchAvailableLessonQueue() async throws -> [LessonQueueItemSnapshot] { queue }
    func fetchRelatedSubjects(ids _: [Int]) async throws -> [SubjectSnapshot] { [] }
    func completeLesson(assignmentID _: Int, startedAt _: Date) async throws {}
    func fetchLessonSession() async -> LessonSessionSnapshot? { session }
    func saveLessonSession(_ session: LessonSessionSnapshot) async { self.session = session }
    func clearLessonSession() async { session = nil }
    func fetchStudySettings() async -> StudySettingsSnapshot {
        StudySettingsSnapshot(
            autoplayAudio: false,
            lessonBatchSize: 5,
            undoButtonEnabled: true,
            lastSyncDate: nil
        )
    }

    func persistLessonSession(_ session: LessonSessionSnapshot) async throws {
        attempts.append(session)
        if attempts.count == 1 {
            throw LessonSessionPersistenceError.replacementFailed
        }
        self.session = session
    }

    func attemptedSnapshots() -> [LessonSessionSnapshot] { attempts }
    func persistedSnapshot() -> LessonSessionSnapshot? { session }
}

private actor FailsFirstLessonCompletionIntentWriteRepository:
    LessonSessionRepositoryProtocol {
    private let queue: [LessonQueueItemSnapshot]
    private var session: LessonSessionSnapshot?
    private var didFailCompletionIntent = false
    private var intentAttempts: [LessonSessionSnapshot] = []
    private var completionAttempts = 0

    init(queue: [LessonQueueItemSnapshot]) {
        self.queue = queue
    }

    func fetchLessonQueue() async throws -> [LessonQueueItemSnapshot] { queue }
    func fetchAvailableLessonQueue() async throws -> [LessonQueueItemSnapshot] { queue }
    func fetchRelatedSubjects(ids _: [Int]) async throws -> [SubjectSnapshot] { [] }
    func completeLesson(assignmentID _: Int, startedAt _: Date) async throws {
        completionAttempts += 1
    }
    func fetchLessonSession() async -> LessonSessionSnapshot? { session }
    func saveLessonSession(_ session: LessonSessionSnapshot) async { self.session = session }
    func clearLessonSession() async { session = nil }
    func fetchStudySettings() async -> StudySettingsSnapshot {
        StudySettingsSnapshot(
            autoplayAudio: false,
            lessonBatchSize: 5,
            undoButtonEnabled: true,
            lastSyncDate: nil
        )
    }

    func persistLessonSession(_ session: LessonSessionSnapshot) async throws {
        if session.pendingCompletionAssignmentID != nil {
            intentAttempts.append(session)
            if !didFailCompletionIntent {
                didFailCompletionIntent = true
                throw LessonSessionPersistenceError.replacementFailed
            }
        }
        self.session = session
    }

    func failedCompletionIntentSnapshot() -> LessonSessionSnapshot? { intentAttempts.first }
    func completionIntentAttempts() -> [LessonSessionSnapshot] { intentAttempts }
    func completionAttemptCount() -> Int { completionAttempts }
}

private actor DelayedFailingFirstLessonSessionPersistenceRepository:
    LessonSessionRepositoryProtocol {
    private let queue: [LessonQueueItemSnapshot]
    private var session: LessonSessionSnapshot?
    private var firstPersistContinuation: CheckedContinuation<Void, Never>?
    private var firstPersistWaiters: [CheckedContinuation<Void, Never>] = []
    private var persistAttempts = 0

    init(queue: [LessonQueueItemSnapshot], session: LessonSessionSnapshot) {
        self.queue = queue
        self.session = session
    }

    func fetchLessonQueue() async throws -> [LessonQueueItemSnapshot] { queue }
    func fetchAvailableLessonQueue() async throws -> [LessonQueueItemSnapshot] { queue }
    func fetchRelatedSubjects(ids _: [Int]) async throws -> [SubjectSnapshot] { [] }
    func completeLesson(assignmentID _: Int, startedAt _: Date) async throws {}
    func fetchLessonSession() async -> LessonSessionSnapshot? { session }
    func saveLessonSession(_ session: LessonSessionSnapshot) async { self.session = session }
    func clearLessonSession() async { session = nil }
    func fetchStudySettings() async -> StudySettingsSnapshot {
        StudySettingsSnapshot(
            autoplayAudio: false,
            lessonBatchSize: 5,
            undoButtonEnabled: true,
            lastSyncDate: nil
        )
    }

    func loadPersistedLessonSession() async throws -> LessonSessionSnapshot? { session }

    func persistLessonSession(_ session: LessonSessionSnapshot) async throws {
        persistAttempts += 1
        if persistAttempts == 1 {
            let waiters = firstPersistWaiters
            firstPersistWaiters = []
            waiters.forEach { $0.resume() }
            await withCheckedContinuation { continuation in
                firstPersistContinuation = continuation
            }
            throw LessonSessionPersistenceError.replacementFailed
        }
        self.session = session
    }

    func waitForFirstPersistAttempt() async {
        guard persistAttempts == 0 else { return }
        await withCheckedContinuation { continuation in
            firstPersistWaiters.append(continuation)
        }
    }

    func releaseFirstPersistWithFailure() {
        firstPersistContinuation?.resume()
        firstPersistContinuation = nil
    }

    func persistedSnapshot() -> LessonSessionSnapshot? { session }
}

private enum ControlledLessonStudyMaterialResolution: Sendable {
    case success(StudyMaterialSnapshot?)
    case failure(String)
}

private actor ControlledLessonStudyMaterialRepository: StudyMaterialRepositoryProtocol {
    private struct RequestWaiter {
        let requestCount: Int
        let continuation: CheckedContinuation<Void, Never>
    }

    private var requests = 0
    private var pending: [
        Int: CheckedContinuation<ControlledLessonStudyMaterialResolution, Error>
    ] = [:]
    private var waiters: [RequestWaiter] = []
    private var requestedSubjects: [Int] = []
    private var cancelledRequests: Set<Int> = []

    func syncStudyMaterials(subjectIDs _: [Int]?) async throws {}

    func fetchStudyMaterial(subjectID: Int) async throws -> StudyMaterialSnapshot? {
        requests += 1
        let request = requests
        requestedSubjects.append(subjectID)
        resumeSatisfiedWaiters()
        let resolution = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                pending[request] = continuation
            }
        } onCancel: {
            Task { await self.cancelRequest(request) }
        }
        switch resolution {
        case .success(let material):
            return material
        case .failure(let message):
            throw NSError(
                domain: "ControlledLessonStudyMaterialRepository",
                code: request,
                userInfo: [NSLocalizedDescriptionKey: message]
            )
        }
    }

    func upsertStudyMaterial(
        subjectID: Int,
        meaningNote: String?,
        readingNote: String?,
        meaningSynonyms: [String]
    ) async throws -> StudyMaterialSnapshot {
        StudyMaterialSnapshot(
            subjectID: subjectID,
            meaningNote: meaningNote,
            readingNote: readingNote,
            meaningSynonyms: meaningSynonyms,
            updatedAt: Date(timeIntervalSince1970: 1)
        )
    }

    func waitForRequest(_ requestCount: Int) async {
        guard requests < requestCount else { return }
        await withCheckedContinuation { continuation in
            waiters.append(
                RequestWaiter(
                    requestCount: requestCount,
                    continuation: continuation
                )
            )
        }
    }

    func resolveRequest(
        _ request: Int,
        with resolution: ControlledLessonStudyMaterialResolution
    ) {
        pending.removeValue(forKey: request)?.resume(returning: resolution)
    }

    func requestCount() -> Int { requests }

    func requestedSubjectIDs() -> [Int] { requestedSubjects }

    func wasRequestCancelled(_ request: Int) -> Bool {
        cancelledRequests.contains(request)
    }

    func waitForCancellation(of request: Int) async {
        while !cancelledRequests.contains(request) {
            await Task.yield()
        }
    }

    private func cancelRequest(_ request: Int) {
        cancelledRequests.insert(request)
        pending.removeValue(forKey: request)?.resume(throwing: CancellationError())
    }

    private func resumeSatisfiedWaiters() {
        var remaining: [RequestWaiter] = []
        for waiter in waiters {
            if requests >= waiter.requestCount {
                waiter.continuation.resume()
            } else {
                remaining.append(waiter)
            }
        }
        waiters = remaining
    }
}

private actor FailsFirstLessonSessionClearRepository: LessonSessionRepositoryProtocol {
    private var clearAttempts = 0

    func fetchLessonQueue() async throws -> [LessonQueueItemSnapshot] { [] }
    func fetchAvailableLessonQueue() async throws -> [LessonQueueItemSnapshot] { [] }
    func fetchRelatedSubjects(ids _: [Int]) async throws -> [SubjectSnapshot] { [] }
    func completeLesson(assignmentID _: Int, startedAt _: Date) async throws {}
    func fetchLessonSession() async -> LessonSessionSnapshot? { nil }
    func saveLessonSession(_: LessonSessionSnapshot) async {}
    func clearLessonSession() async {}
    func fetchStudySettings() async -> StudySettingsSnapshot {
        StudySettingsSnapshot(
            autoplayAudio: false,
            lessonBatchSize: 5,
            undoButtonEnabled: true,
            lastSyncDate: nil
        )
    }

    func discardPersistedLessonSession() async throws {
        clearAttempts += 1
        if clearAttempts == 1 {
            throw LessonSessionPersistenceError.replacementFailed
        }
    }

    func clearAttemptCount() -> Int { clearAttempts }
}

private actor QuarantinedLessonSessionRepository: LessonSessionRepositoryProtocol {
    private let queue: [LessonQueueItemSnapshot]
    private var isQuarantined = true
    private var resets = 0
    private var persists = 0
    private var session: LessonSessionSnapshot?

    init(queue: [LessonQueueItemSnapshot]) {
        self.queue = queue
    }

    func fetchLessonQueue() async throws -> [LessonQueueItemSnapshot] { queue }
    func fetchAvailableLessonQueue() async throws -> [LessonQueueItemSnapshot] { queue }
    func fetchRelatedSubjects(ids _: [Int]) async throws -> [SubjectSnapshot] { [] }
    func completeLesson(assignmentID _: Int, startedAt _: Date) async throws {}
    func fetchLessonSession() async -> LessonSessionSnapshot? { session }
    func saveLessonSession(_ session: LessonSessionSnapshot) async { self.session = session }
    func clearLessonSession() async { session = nil }
    func fetchStudySettings() async -> StudySettingsSnapshot {
        StudySettingsSnapshot(
            autoplayAudio: false,
            lessonBatchSize: 5,
            undoButtonEnabled: true,
            lastSyncDate: nil
        )
    }

    func loadPersistedLessonSession() async throws -> LessonSessionSnapshot? {
        guard !isQuarantined else {
            throw LessonSessionPersistenceError.corruptedSessionQuarantined
        }
        return session
    }

    func persistLessonSession(_ session: LessonSessionSnapshot) async throws {
        guard !isQuarantined else {
            throw LessonSessionPersistenceError.corruptedSessionQuarantined
        }
        persists += 1
        self.session = session
    }

    func resetLessonSessionPersistence() async throws {
        resets += 1
        isQuarantined = false
        session = nil
    }

    func resetCount() -> Int { resets }
    func persistCount() -> Int { persists }
}

private actor DelayedFirstLessonSessionPersistenceRepository: LessonSessionRepositoryProtocol {
    private let queue: [LessonQueueItemSnapshot]
    private var session: LessonSessionSnapshot?
    private var firstSaveContinuation: CheckedContinuation<Void, Never>?
    private var firstSaveWaiters: [CheckedContinuation<Void, Never>] = []
    private var saveAttemptCount = 0
    private var activeSaveCount = 0
    private var observedMaximumConcurrentSaveCount = 0

    init(queue: [LessonQueueItemSnapshot], session: LessonSessionSnapshot) {
        self.queue = queue
        self.session = session
    }

    func fetchLessonQueue() async throws -> [LessonQueueItemSnapshot] { queue }
    func fetchAvailableLessonQueue() async throws -> [LessonQueueItemSnapshot] { queue }
    func fetchRelatedSubjects(ids _: [Int]) async throws -> [SubjectSnapshot] { [] }
    func completeLesson(assignmentID _: Int, startedAt _: Date) async throws {}
    func fetchLessonSession() async -> LessonSessionSnapshot? { session }

    func saveLessonSession(_ session: LessonSessionSnapshot) async {
        saveAttemptCount += 1
        activeSaveCount += 1
        observedMaximumConcurrentSaveCount = max(
            observedMaximumConcurrentSaveCount,
            activeSaveCount
        )
        if saveAttemptCount == 1 {
            let waiters = firstSaveWaiters
            firstSaveWaiters = []
            waiters.forEach { $0.resume() }
            await withCheckedContinuation { continuation in
                firstSaveContinuation = continuation
            }
        }
        self.session = session
        activeSaveCount -= 1
    }

    func clearLessonSession() async { session = nil }

    func fetchStudySettings() async -> StudySettingsSnapshot {
        StudySettingsSnapshot(
            autoplayAudio: false,
            lessonBatchSize: 5,
            undoButtonEnabled: true,
            lastSyncDate: nil
        )
    }

    func waitForFirstSaveAttempt() async {
        guard saveAttemptCount == 0 else { return }
        await withCheckedContinuation { continuation in
            firstSaveWaiters.append(continuation)
        }
    }

    func releaseFirstSave() {
        firstSaveContinuation?.resume()
        firstSaveContinuation = nil
    }

    func maximumConcurrentSaveCount() -> Int {
        observedMaximumConcurrentSaveCount
    }
}

private actor ControlledLessonRelationshipRepository: LessonSessionRepositoryProtocol {
    private struct Request {
        let id: Int
        let requestedIDs: [Int]
    }

    private struct RequestWaiter {
        let requestedIDs: [Int]
        let occurrence: Int
        let continuation: CheckedContinuation<Void, Never>
    }

    private struct ControlledFailure: LocalizedError {
        let message: String

        var errorDescription: String? { message }
    }

    private let queue: [LessonQueueItemSnapshot]
    private let storesSession: Bool
    private var session: LessonSessionSnapshot?
    private var requests: [Request] = []
    private var pending: [Int: CheckedContinuation<[SubjectSnapshot], Error>] = [:]
    private var waiters: [RequestWaiter] = []
    private var completedAssignmentIDs: [Int] = []
    private var requestLimits: [(requestedIDs: [Int], allowedCount: Int)] = []

    init(
        queue: [LessonQueueItemSnapshot],
        session: LessonSessionSnapshot? = nil
    ) {
        self.queue = queue
        storesSession = session != nil
        self.session = session
    }

    func fetchLessonQueue() async throws -> [LessonQueueItemSnapshot] {
        queue
    }

    func fetchAvailableLessonQueue() async throws -> [LessonQueueItemSnapshot] {
        queue
    }

    func fetchRelatedSubjects(ids: [Int]) async throws -> [SubjectSnapshot] {
        guard !ids.isEmpty else { return [] }
        let request = Request(id: requests.count, requestedIDs: ids)
        requests.append(request)
        resumeSatisfiedWaiters()
        if let limit = requestLimits.first(where: { $0.requestedIDs == ids }),
           requestCount(ids: ids) > limit.allowedCount {
            throw ControlledFailure(message: "Unexpected duplicate request for \(ids)")
        }
        return try await withCheckedThrowingContinuation { continuation in
            pending[request.id] = continuation
        }
    }

    func completeLesson(assignmentID: Int, startedAt _: Date) async throws {
        completedAssignmentIDs.append(assignmentID)
    }

    func fetchLessonSession() async -> LessonSessionSnapshot? { session }
    func saveLessonSession(_ session: LessonSessionSnapshot) async {
        guard storesSession else { return }
        self.session = session
    }
    func clearLessonSession() async {
        guard storesSession else { return }
        session = nil
    }

    func loadPersistedLessonSession() async throws -> LessonSessionSnapshot? { session }
    func persistLessonSession(_ session: LessonSessionSnapshot) async throws {
        guard storesSession else { return }
        self.session = session
    }
    func discardPersistedLessonSession() async throws {
        guard storesSession else { return }
        session = nil
    }

    func fetchStudySettings() async -> StudySettingsSnapshot {
        StudySettingsSnapshot(
            autoplayAudio: false,
            lessonBatchSize: 5,
            undoButtonEnabled: true,
            lastSyncDate: nil
        )
    }

    func waitForRequest(ids: [Int], occurrence: Int = 1) async {
        guard requestCount(ids: ids) < occurrence else { return }
        await withCheckedContinuation { continuation in
            waiters.append(
                RequestWaiter(
                    requestedIDs: ids,
                    occurrence: occurrence,
                    continuation: continuation
                )
            )
        }
    }

    func resolveRequest(
        ids: [Int],
        occurrence: Int = 1,
        subjects: [SubjectSnapshot]
    ) {
        guard let requestID = matchingRequestID(ids: ids, occurrence: occurrence),
              let continuation = pending.removeValue(forKey: requestID) else {
            return
        }
        continuation.resume(returning: subjects)
    }

    func failRequest(ids: [Int], occurrence: Int = 1, message: String) {
        guard let requestID = matchingRequestID(ids: ids, occurrence: occurrence),
              let continuation = pending.removeValue(forKey: requestID) else {
            return
        }
        continuation.resume(throwing: ControlledFailure(message: message))
    }

    func requestedIDs() -> [[Int]] {
        requests.map(\.requestedIDs)
    }

    func attemptedLessonAssignmentIDs() -> [Int] {
        completedAssignmentIDs
    }

    func rejectRequests(ids: [Int], afterAllowedCount allowedCount: Int) {
        requestLimits.removeAll { $0.requestedIDs == ids }
        requestLimits.append((requestedIDs: ids, allowedCount: allowedCount))
    }

    private func requestCount(ids: [Int]) -> Int {
        requests.count { $0.requestedIDs == ids }
    }

    private func matchingRequestID(ids: [Int], occurrence: Int) -> Int? {
        requests.filter { $0.requestedIDs == ids }.dropFirst(occurrence - 1).first?.id
    }

    private func resumeSatisfiedWaiters() {
        var remaining: [RequestWaiter] = []
        for waiter in waiters {
            if requestCount(ids: waiter.requestedIDs) >= waiter.occurrence {
                waiter.continuation.resume()
            } else {
                remaining.append(waiter)
            }
        }
        waiters = remaining
    }
}

private actor ControlledLessonCompletionRepository: LessonSessionRepositoryProtocol {
    private let queue: [LessonQueueItemSnapshot]
    private var session: LessonSessionSnapshot?
    private var completionAttempts = 0
    private var completionContinuations: [CheckedContinuation<Void, Never>] = []
    private var completionWaiters: [CheckedContinuation<Void, Never>] = []
    private var reconciliationAttempts = 0
    private var reconciliationContinuations: [CheckedContinuation<LessonCompletionReconciliation, Never>] = []
    private var inFlightCompletionReconciliationContinuations: [
        CheckedContinuation<LessonCompletionReconciliation, Never>
    ] = []
    private var reconciliationWaiters: [CheckedContinuation<Void, Never>] = []

    init(queue: [LessonQueueItemSnapshot], session: LessonSessionSnapshot?) {
        self.queue = queue
        self.session = session
    }

    func fetchLessonQueue() async throws -> [LessonQueueItemSnapshot] {
        queue
    }

    func fetchAvailableLessonQueue() async throws -> [LessonQueueItemSnapshot] {
        queue
    }

    func fetchRelatedSubjects(ids: [Int]) async throws -> [SubjectSnapshot] {
        []
    }

    func completeLesson(assignmentID: Int, startedAt _: Date) async throws {
        completionAttempts += 1
        let waiters = completionWaiters
        completionWaiters = []
        waiters.forEach { $0.resume() }
        await withCheckedContinuation { continuation in
            completionContinuations.append(continuation)
        }
    }

    func reconcileLessonCompletion(
        assignmentID: Int
    ) async throws -> LessonCompletionReconciliation {
        reconciliationAttempts += 1
        let waiters = reconciliationWaiters
        reconciliationWaiters = []
        waiters.forEach { $0.resume() }
        if !completionContinuations.isEmpty {
            return await withCheckedContinuation { continuation in
                inFlightCompletionReconciliationContinuations.append(continuation)
            }
        }
        return await withCheckedContinuation { continuation in
            reconciliationContinuations.append(continuation)
        }
    }

    func fetchLessonSession() async -> LessonSessionSnapshot? {
        session
    }

    func saveLessonSession(_ session: LessonSessionSnapshot) async {
        self.session = session
    }

    func clearLessonSession() async {
        session = nil
    }

    func fetchStudySettings() async -> StudySettingsSnapshot {
        StudySettingsSnapshot(
            autoplayAudio: false,
            lessonBatchSize: 5,
            undoButtonEnabled: true,
            lastSyncDate: nil
        )
    }

    func waitForReconciliationAttempt() async {
        guard reconciliationAttempts == 0 else { return }
        await withCheckedContinuation { continuation in
            reconciliationWaiters.append(continuation)
        }
    }

    func completionAttemptCount() -> Int {
        completionAttempts
    }

    func waitForCompletionAttempt() async {
        guard completionAttempts == 0 else { return }
        await withCheckedContinuation { continuation in
            completionWaiters.append(continuation)
        }
    }

    func finishCompletionRequests() {
        let continuations = completionContinuations
        completionContinuations = []
        continuations.forEach { $0.resume() }
        let reconciliationContinuations = inFlightCompletionReconciliationContinuations
        inFlightCompletionReconciliationContinuations = []
        reconciliationContinuations.forEach { $0.resume(returning: .confirmedStarted) }
    }

    func reconciliationAttemptCount() -> Int {
        reconciliationAttempts
    }

    func finishReconciliationRequests(result: LessonCompletionReconciliation) {
        let continuations = reconciliationContinuations
        reconciliationContinuations = []
        continuations.forEach { $0.resume(returning: result) }
    }
}

private struct ReplayIsolationObservations: Equatable, Sendable {
    let lessonQueueFetches: Int
    let availableQueueFetches: Int
    let sessionReads: Int
    let sessionWrites: Int
    let sessionClears: Int
    let sessionResets: Int
    let assignmentCompletions: Int
    let completionReconciliations: Int
}

private actor ReplayIsolationLessonRepository: LessonSessionRepositoryProtocol {
    private var lessonQueueFetches = 0
    private var availableQueueFetches = 0
    private var sessionReads = 0
    private var sessionWrites = 0
    private var sessionClears = 0
    private var sessionResets = 0
    private var assignmentCompletions = 0
    private var completionReconciliations = 0

    func fetchLessonQueue() async throws -> [LessonQueueItemSnapshot] {
        lessonQueueFetches += 1
        return []
    }

    func fetchAvailableLessonQueue() async throws -> [LessonQueueItemSnapshot] {
        availableQueueFetches += 1
        return []
    }

    func fetchRelatedSubjects(ids: [Int]) async throws -> [SubjectSnapshot] {
        []
    }

    func completeLesson(assignmentID: Int, startedAt _: Date) async throws {
        assignmentCompletions += 1
    }

    func reconcileLessonCompletion(
        assignmentID: Int
    ) async throws -> LessonCompletionReconciliation {
        completionReconciliations += 1
        return .confirmedNotStarted
    }

    func fetchLessonSession() async -> LessonSessionSnapshot? {
        sessionReads += 1
        return nil
    }

    func saveLessonSession(_ session: LessonSessionSnapshot) async {
        sessionWrites += 1
    }

    func clearLessonSession() async {
        sessionClears += 1
    }

    func loadPersistedLessonSession() async throws -> LessonSessionSnapshot? {
        sessionReads += 1
        return nil
    }

    func persistLessonSession(_ session: LessonSessionSnapshot) async throws {
        sessionWrites += 1
    }

    func discardPersistedLessonSession() async throws {
        sessionClears += 1
    }

    func resetLessonSessionPersistence() async throws {
        sessionResets += 1
    }

    func fetchStudySettings() async -> StudySettingsSnapshot {
        StudySettingsSnapshot(
            autoplayAudio: false,
            lessonBatchSize: 5,
            undoButtonEnabled: true,
            lastSyncDate: nil
        )
    }

    func observations() -> ReplayIsolationObservations {
        ReplayIsolationObservations(
            lessonQueueFetches: lessonQueueFetches,
            availableQueueFetches: availableQueueFetches,
            sessionReads: sessionReads,
            sessionWrites: sessionWrites,
            sessionClears: sessionClears,
            sessionResets: sessionResets,
            assignmentCompletions: assignmentCompletions,
            completionReconciliations: completionReconciliations
        )
    }
}

private actor ControlledUsagePatternRepository: UsagePatternRepositoryProtocol {
    private let initialPatterns: [UsagePattern]
    private var requestCount = 0
    private var continuations: [Int: CheckedContinuation<[UsagePattern], Error>] = [:]

    init(initialPatterns: [UsagePattern]) {
        self.initialPatterns = initialPatterns
    }

    func fetchUsagePatterns(for _: SubjectSnapshot) async throws -> [UsagePattern] {
        requestCount += 1
        let request = requestCount
        guard request > 1 else { return initialPatterns }
        return try await withCheckedThrowingContinuation { continuation in
            continuations[request] = continuation
        }
    }

    func waitForRequest(_ request: Int) async {
        while requestCount < request || continuations[request] == nil {
            await Task.yield()
        }
    }

    func resolveRequest(_ request: Int, with result: Result<[UsagePattern], Error>) {
        guard let continuation = continuations.removeValue(forKey: request) else { return }
        continuation.resume(with: result)
    }
}
