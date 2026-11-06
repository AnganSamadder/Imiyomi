import XCTest
import Foundation
@testable import WaniKani
@testable import WaniKaniCore

@MainActor
final class FixtureHistoryLessonReplayTests: XCTestCase {
    private let flag = "-FixtureHistoryLessonReplay"
    private let studyPrefixes = ["FixtureAccount.", "LessonSession.", "ReviewSession."]

    func test_replayPreservesSettledDraftJournalsOrdinaryLessonsAndFutureQueue() async throws {
        try await checkReplayInvariant(wrongFeedback: false)
    }

    func test_replayPreservesWrongFeedbackUndoAndFutureQueue() async throws {
        try await checkReplayInvariant(wrongFeedback: true)
    }

    func test_legacyReviewNavigationReplayResolvesBrowserCardsWithoutChangingOrdinaryLessons() async throws {
        let runID = freshRunID()
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let container = try UITestDashboardFixture.makeValidatedContainer(
            for: .reviewVocabulary, fixtureRunID: runID,
            arguments: ["-UITesting", "-UITestScenario", "reviewVocabulary", "-FixtureReviewSubjectNavigation"],
            audioAssetProvider: FixtureSilentAudioAssetWriter()
        )
        let reviews = container.makeReviewsViewModel()
        await reviews.load()
        reviews.userAnswer = "incorrect fixture answer"
        await reviews.submitCurrentAnswer()
        XCTAssertEqual(reviews.lastAnswerCorrect, false)
        XCTAssertTrue(reviews.canUndo)
        // Root constructs the ordinary lesson reader before presenting Reviews.
        // The legacy reader lazily installs its fixed day anchor during setup.
        _ = container.makeFixtureLessonSessionRepository()
        XCTAssertNotNil(try fixtureDefaults(runID).object(forKey: "LessonSession.seedDayAnchor"))
        let before = protectedStudyState(runID)
        let mutations = container.isolation.snapshot().records
        let snapshot = try await container.makeFixtureReviewSessionRepository().fetchReviewSession()
        let replay = container.makeLessonContentReplayViewModel(request: retainedHistoryRequest(reviews))
        await replay.load()
        XCTAssertEqual(replay.relatedComponentsState.subjects.map(\.id), [302, 303])
        try await checkDefinitionCards(replay: replay, container: container)
        replay.finishContentReplay()
        XCTAssertEqual(replay.state, .complete)
        let ordinary = container.makeFixtureLessonSessionRepository()
        let unrelated = try await ordinary.fetchRelatedSubjects(ids: [302, 303])
        XCTAssertTrue(unrelated.isEmpty, "Browser definitions belong only to the explicit replay reader.")
        let after = try await container.makeFixtureReviewSessionRepository().fetchReviewSession()
        XCTAssertEqual(after, snapshot)
        XCTAssertTrue(protectedStudyState(runID).isEqual(before))
        XCTAssertEqual(container.isolation.snapshot().records, mutations)
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
        XCTAssertTrue(reviews.canUndo)
        await reviews.undo()
        XCTAssertEqual(reviews.phase, .answering)
        XCTAssertTrue(reviews.attemptHistory.isEmpty)
    }
}

private extension FixtureHistoryLessonReplayTests {
    func checkReplayInvariant(wrongFeedback: Bool) async throws {
        let runID = freshRunID()
        let controlID = freshRunID()
        defer {
            RootAppRuntime.disposeFixtureState(runID: runID)
            RootAppRuntime.disposeFixtureState(runID: controlID)
        }
        let container = try makeContainer(runID: runID)
        let ordinaryLessons = container.makeLessonsViewModel()
        await ordinaryLessons.load()
        await ordinaryLessons.showNextStudySubject()
        XCTAssertEqual(ordinaryLessons.currentSubject?.id, 101)
        let reviews = container.makeReviewsViewModel()
        await reviews.load()
        try await gradeIntoRealHistory(reviews)
        if wrongFeedback {
            reviews.userAnswer = "incorrect fixture answer"
            await reviews.submitCurrentAnswer()
            XCTAssertEqual(reviews.lastAnswerCorrect, false)
            XCTAssertTrue(reviews.canUndo)
        } else {
            reviews.userAnswer = "retained unsubmitted draft"
        }
        // Settle the real view lifecycle save before the baseline. Review keys
        // remain fully protected; only replay-position metadata may change.
        await reviews.persistVisibleSessionFromView()
        let baseline = try await capture(container)
        XCTAssertEqual(baseline.review.userAnswer, wrongFeedback
            ? "incorrect fixture answer" : "retained unsubmitted draft")
        XCTAssertNotNil(baseline.review.queueRandomState)
        XCTAssertGreaterThanOrEqual(Set(baseline.review.attemptHistory.map(\.subjectID)).count, 3)
        if wrongFeedback { XCTAssertNotNil(baseline.review.undo) }
        let control = try makeContainer(runID: controlID)
        try copyStudyState(from: runID, to: controlID)
        try await exerciseReplay(reviews: reviews, container: container)
        try await assertUnchanged(baseline, container: container, reviews: reviews)
        // Account reconstruction consumes the actual retained RNG and journals;
        // control receives the exact same normally graded pre-replay state.
        let reconstructed = container.makeReviewsViewModel()
        let untouched = control.makeReviewsViewModel()
        await reconstructed.load()
        await untouched.load()
        XCTAssertEqual(reconstructed.prompt, reviews.prompt)
        XCTAssertEqual(reconstructed.userAnswer, reviews.userAnswer)
        XCTAssertEqual(reconstructed.phase, reviews.phase)
        try await compareFutureQueue(reconstructed, untouched, container: container, control: control)
    }

    struct Baseline {
        let review: ReviewSessionSnapshot
        let account: HermeticFixtureAccountProjection
        let lesson: LessonSessionSnapshot
        let queue: [LessonQueueItemSnapshot]
        let allowance: Int
        let acceptedIDs: Set<Int>
        let protectedState: NSDictionary
        let mutations: [FixtureMutationRecord]
    }

    func capture(_ container: UITestDashboardAppContainer) async throws -> Baseline {
        let repository = container.makeFixtureReviewSessionRepository()
        let saved = try await repository.fetchReviewSession()
        let lessonRepository = container.makeFixtureLessonSessionRepository()
        let lesson = try await lessonRepository.loadPersistedLessonSession()
        let projection = try XCTUnwrap(container.accountProjection)
        let account = try await projection.snapshot()
        let queue = try await lessonRepository.fetchAvailableLessonQueue()
        let allowance = try await lessonRepository.fetchDailyLessonAllowance()
        let acceptedIDs = await repository.acceptedReviewAssignmentIDs()
        return Baseline(
            review: try XCTUnwrap(saved), account: account, lesson: try XCTUnwrap(lesson),
            queue: queue, allowance: allowance, acceptedIDs: acceptedIDs,
            protectedState: protectedStudyState(container.fixtureRunID),
            mutations: container.isolation.snapshot().records
        )
    }

    func assertUnchanged(
        _ baseline: Baseline, container: UITestDashboardAppContainer, reviews: ReviewSessionViewModel
    ) async throws {
        let after = try await capture(container)
        XCTAssertEqual(after.review, baseline.review) // Includes RNG, order, step, Undo, wrap-up and audio offset.
        XCTAssertEqual(after.account, baseline.account)
        XCTAssertEqual(after.lesson, baseline.lesson)
        XCTAssertEqual(after.queue, baseline.queue)
        XCTAssertEqual(after.allowance, baseline.allowance)
        XCTAssertEqual(after.acceptedIDs, baseline.acceptedIDs)
        XCTAssertEqual(after.mutations, baseline.mutations)
        XCTAssertTrue(after.protectedState.isEqual(baseline.protectedState))
        XCTAssertEqual(reviews.userAnswer, baseline.review.userAnswer)
        XCTAssertEqual(reviews.attemptHistory.map(\.id), baseline.review.attemptHistory.map(\.id))
        XCTAssertEqual(reviews.canUndo, baseline.review.canUndo)
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
    }

    func gradeIntoRealHistory(_ reviews: ReviewSessionViewModel) async throws {
        for _ in 0..<10 {
            XCTAssertEqual(reviews.state, .ready)
            let subject = try XCTUnwrap(reviews.currentSubject)
            let prompt = try XCTUnwrap(reviews.prompt)
            reviews.userAnswer = try XCTUnwrap(prompt.questionType == .meaning
                ? subject.acceptedMeanings.first : subject.acceptedReadings.first)
            await reviews.submitCurrentAnswer()
            XCTAssertEqual(reviews.lastAnswerCorrect, true)
            await reviews.next()
            if Set([301, 302, 303]).isSubset(of: Set(reviews.attemptHistory.map(\.subject.id))) {
                XCTAssertEqual(reviews.phase, .answering)
                XCTAssertNotNil(reviews.currentSubject)
                return
            }
        }
        XCTFail("Normal grading never retained the three related review subjects.")
    }

    func retainedHistoryRequest(_ reviews: ReviewSessionViewModel) -> LessonContentReplayRequest {
        let decision = ReviewHistoryLessonReplayPolicy.decision(
            records: reviews.attemptHistory,
            presentationEffectsAllowed: reviews.presentationEffectsAllowed,
            isComplete: reviews.state == .complete,
            isGenerationOpen: !reviews.areAccountEffectsClosed
        )
        guard case .available(let request) = decision else {
            XCTFail("The retained, open History must be eligible for replay")
            return LessonContentReplayRequest(orderedSubjectIDs: [], subjects: [])
        }
        return request
    }

    func exerciseReplay(
        reviews: ReviewSessionViewModel, container: UITestDashboardAppContainer
    ) async throws {
        let request = retainedHistoryRequest(reviews)
        let ids = request.orderedSubjects.map(\.id)
        XCTAssertGreaterThanOrEqual(ids.count, 3)
        XCTAssertTrue(Set(ids).isDisjoint(with: Set(6101...6104)))
        let replay = container.makeLessonContentReplayViewModel(request: request)
        await replay.load()
        XCTAssertEqual(replay.state, .studying)
        for id in ids {
            XCTAssertEqual(replay.currentSubject?.id, id)
            try await checkDefinitionCards(replay: replay, container: container)
            if id != ids.last { await replay.showNextStudySubject() }
        }
        await replay.showPreviousStudySubject()
        let middleID = try XCTUnwrap(replay.currentSubject?.id)
        container.saveLessonContentReplayPosition(subjectID: middleID, orderedSubjectIDs: ids)
        let restoredID = container.restoredLessonContentReplaySubjectID(orderedSubjectIDs: ids)
        XCTAssertEqual(restoredID, middleID)
        let restored = container.makeLessonContentReplayViewModel(request: LessonContentReplayRequest(
            orderedSubjectIDs: ids, subjects: request.subjects, restoredSubjectID: restoredID
        ))
        await restored.load()
        XCTAssertEqual(restored.currentSubject?.id, middleID)
        await restored.showNextStudySubject()
        XCTAssertEqual(restored.currentSubject?.id, ids.last)
        restored.finishContentReplay()
        XCTAssertEqual(restored.state, .complete)
        container.saveLessonContentReplayPosition(subjectID: nil, orderedSubjectIDs: ids)
        XCTAssertNil(container.restoredLessonContentReplaySubjectID(orderedSubjectIDs: ids))
    }

    func checkDefinitionCards(
        replay: LessonSessionViewModel, container: UITestDashboardAppContainer
    ) async throws {
        let subject = try XCTUnwrap(replay.currentSubject)
        XCTAssertEqual(replay.relatedComponentsState.subjects.map(\.id), subject.componentSubjectIDs)
        XCTAssertEqual(replay.relatedExamplesState.subjects.map(\.id), subject.amalgamationSubjectIDs)
        let targets = replay.relatedComponentsState.subjects + replay.relatedExamplesState.subjects
        for target in targets {
            let detail = container.makeSubjectDetailViewModel(subjectID: target.id)
            await detail.load(includesAdjacentSubjects: false)
            XCTAssertEqual(detail.state, .loaded)
            let resolved = try XCTUnwrap(detail.subject)
            XCTAssertEqual(resolved, target)
            XCTAssertEqual(detail.componentSubjects.map(\.id), target.componentSubjectIDs)
            XCTAssertEqual(detail.amalgamationSubjects.map(\.id), target.amalgamationSubjectIDs)
            if target.id == 302 {
                let room = try XCTUnwrap(detail.amalgamationSubjects.first { $0.id == 301 })
                let recursive = container.makeSubjectDetailViewModel(subjectID: room.id)
                await recursive.load(includesAdjacentSubjects: false)
                XCTAssertEqual(recursive.subject, room)
                XCTAssertEqual(recursive.componentSubjects.map(\.id), [302, 303])
            }
        }
    }

}

private extension FixtureHistoryLessonReplayTests {
    func compareFutureQueue(
        _ replayed: ReviewSessionViewModel, _ untouched: ReviewSessionViewModel,
        container: UITestDashboardAppContainer, control: UITestDashboardAppContainer
    ) async throws {
        let repository = container.makeFixtureReviewSessionRepository()
        let controlRepository = control.makeFixtureReviewSessionRepository()
        var prompts: [ReviewSessionQueueEntrySnapshot] = []
        var injectedMistake = false
        for _ in 0..<12 {
            let lhs = try await repository.fetchReviewSession()
            let rhs = try await controlRepository.fetchReviewSession()
            let left = try XCTUnwrap(lhs)
            let right = try XCTUnwrap(rhs)
            XCTAssertEqual(left.currentItem, right.currentItem)
            XCTAssertEqual(left.queueRandomState, right.queueRandomState)
            XCTAssertEqual(left.readyOrder, right.readyOrder)
            XCTAssertEqual(left.delayedOrder, right.delayedOrder)
            XCTAssertEqual(left.stepCount, right.stepCount)
            XCTAssertEqual(replayed.phase, untouched.phase)
            if let item = left.currentItem { prompts.append(item) }
            if replayed.phase == .feedback {
                await replayed.undo()
                await untouched.undo()
            } else if replayed.state == .ready {
                let subject = try XCTUnwrap(replayed.currentSubject)
                let prompt = try XCTUnwrap(replayed.prompt)
                let answer = try XCTUnwrap(prompt.questionType == .meaning
                    ? subject.acceptedMeanings.first : subject.acceptedReadings.first)
                // A fresh mistake wakes delayed retries, so equal current text
                // alone cannot satisfy the future-sequence assertion.
                replayed.userAnswer = injectedMistake ? answer : "incorrect fixture answer"
                injectedMistake = true
                untouched.userAnswer = replayed.userAnswer
                await replayed.submitCurrentAnswer()
                await untouched.submitCurrentAnswer()
                await replayed.next()
                await untouched.next()
            } else { break }
        }
        XCTAssertGreaterThanOrEqual(prompts.count, 3)
        XCTAssertGreaterThanOrEqual(Set(prompts.map(\.subjectID)).count, 2)
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
        XCTAssertTrue(control.isolation.snapshot().externalRequests.isEmpty)
    }

    func makeContainer(
        runID: String, dedicated: Bool = true, extraArguments: [String] = []
    ) throws -> UITestDashboardAppContainer {
        try validatedContainer(runID: runID, arguments: [
            "-UITesting", "-FixtureAccount", "-FixtureAccountAuthenticated",
            "-FixtureAccountScenario", "activeMidLevel"
        ] + (dedicated ? [flag] : []) + extraArguments)
    }

    func validatedContainer(runID: String, arguments: [String]) throws -> UITestDashboardAppContainer {
        let environment = ["WANIKANI_UI_TEST_RUN_ID": runID, "WANIKANI_UI_TESTING": "1",
                           "WANIKANI_NETWORK_DENY_ALL": "1"]
        XCTAssertEqual(NetworkRequestPolicy.resolved(arguments: arguments, environment: environment), .denyAll)
        return try UITestDashboardFixture.makeValidatedContainer(
            for: .activeMidLevel, fixtureScenario: .activeMidLevel, fixtureRunID: runID,
            arguments: arguments, audioAssetProvider: FixtureSilentAudioAssetWriter()
        )
    }

    func freshRunID() -> String { "history-replay-\(UUID().uuidString)" }

    func fixtureDefaults(_ runID: String) throws -> UserDefaults {
        try XCTUnwrap(UserDefaults(suiteName: "WaniKani.Fixtures.Account.\(runID)"))
    }

    func domain(_ runID: String) -> NSDictionary {
        let suite = "WaniKani.Fixtures.Account.\(runID)"
        return NSDictionary(dictionary: UserDefaults(suiteName: suite)?.persistentDomain(forName: suite) ?? [:])
    }

    func protectedStudyState(_ runID: String) -> NSDictionary {
        let values = domain(runID) as? [String: Any] ?? [:]
        return NSDictionary(dictionary: values.filter { key, _ in studyPrefixes.contains { key.hasPrefix($0) } })
    }

    func copyStudyState(from sourceID: String, to targetID: String) throws {
        let values = protectedStudyState(sourceID) as? [String: Any] ?? [:]
        let defaults = try fixtureDefaults(targetID)
        for (key, value) in values { defaults.set(value, forKey: key) }
    }
}
