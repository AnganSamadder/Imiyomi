import XCTest
@testable import WaniKaniCore
@testable import WaniKani

@MainActor
final class ReviewStaleWorkRecoveryTests: XCTestCase {
    func test_todayPrefetchLeavesNoNewReviewJournalAndStillRestoresADraft() async {
        let repository = MockReviewSessionRepository()
        repository.mockAssignments = [assignment(stage: 4)]
        let model = makeSUT(repository)
        await model.prefetchIfNeeded()
        XCTAssertEqual(model.state, .ready)
        XCTAssertNotNil(model.prompt)
        XCTAssertTrue(repository.reviewSessionSnapshot == nil, "Browsing Today must not create an unfinished review")

        model.userAnswer = "a draft"
        await model.persistVisibleSessionFromView()
        XCTAssertEqual(repository.reviewSessionSnapshot?.userAnswer, "a draft")
        let restored = makeSUT(repository)
        await restored.prefetchIfNeeded()
        XCTAssertEqual(restored.userAnswer, "a draft")
        XCTAssertEqual(repository.reviewSessionSnapshot?.userAnswer, "a draft")
        XCTAssertTrue(repository.submitReviewCalls.isEmpty)
    }

    func test_offlineMissingGradingDataPreservesAnExistingReviewDraft() async throws {
        let repository = MockReviewSessionRepository()
        repository.mockAssignments = [assignment(stage: 4)]
        let visible = makeSUT(repository)
        await visible.load()
        visible.userAnswer = "saved draft"
        await visible.persistVisibleSessionFromView()
        let saved = try XCTUnwrap(repository.reviewSessionSnapshot)

        let offline = makeSUT(repository)
        offline.setOfflineReviewAuthorization { 60 }
        await offline.load()

        guard case .failed(let message) = offline.state else { return XCTFail("Expected a local preparation failure") }
        XCTAssertTrue(message.contains("grading data"))
        XCTAssertEqual(offline.staleReviewCount, 0)
        XCTAssertEqual(repository.reviewSessionSnapshot, saved)
        XCTAssertTrue(repository.quarantineStaleReviewWorkRequests.isEmpty)
        XCTAssertTrue(repository.submitReviewCalls.isEmpty)
    }

    func test_offlineReviewsGradeCachedSynonymsAndSaveAcrossRelaunchWithoutPosting() async throws {
        let repository = MockReviewSessionRepository()
        repository.mockAssignments = [assignment(stage: 4)]
        let materials = MockStudyMaterialRepository()
        materials.offlineSynonyms = [420: ["Learning"]]
        let first = makeSUT(repository, materials: materials)
        first.setOfflineReviewAuthorization { 60 }
        await first.load()
        var openedEditor = false
        await first.performStudyMaterialEditorRead { openedEditor = true }
        let savedEdit = await first.performStudyMaterialEditorSave {
            openedEditor = true
            return true
        }
        XCTAssertFalse(openedEditor)
        XCTAssertFalse(savedEdit)
        for _ in 0..<2 {
            first.userAnswer = first.prompt?.questionType == .meaning ? "Learning" : "がく"
            await first.submitCurrentAnswer()
            XCTAssertEqual(first.lastAnswerCorrect, true)
            XCTAssertEqual(first.feedbackActionTitle, "Next →")
            await first.next()
        }

        XCTAssertEqual(first.state, .complete)
        XCTAssertEqual(first.offlineReviewsSaved, 1)
        XCTAssertEqual(repository.offlineCompletions.count, 1)
        XCTAssertTrue(repository.submitReviewCalls.isEmpty)
        XCTAssertTrue(repository.reviewMutations.isEmpty)
        let recovered = makeSUT(repository, materials: materials)
        recovered.setOfflineReviewAuthorization { 60 }
        await recovered.load()
        XCTAssertEqual(recovered.offlineReviewsSaved, 1)
        XCTAssertNil(recovered.prompt)
        XCTAssertEqual(recovered.remainingQuestionCount, 0)
        XCTAssertTrue(repository.submitReviewCalls.isEmpty)
    }

    func test_offlineReconnectRequiresALoadedQueueAndSuccessfulDraftSave() async throws {
        let repository = MockReviewSessionRepository()
        repository.mockAssignments = [assignment(stage: 4)]
        let materials = MockStudyMaterialRepository()
        materials.offlineSynonyms = [420: []]
        let model = makeSUT(repository, materials: materials)
        model.setOfflineReviewAuthorization { 60 }
        XCTAssertFalse(model.canReconnectOfflineReviews)
        let idleReconnect = await model.prepareForOfflineReconnect()
        XCTAssertFalse(idleReconnect)
        await model.load()
        XCTAssertTrue(model.canReconnectOfflineReviews)
        let previous = try XCTUnwrap(repository.reviewSessionSnapshot)
        model.userAnswer = "A newer draft"
        repository.saveReviewSessionError = NetworkError.noConnection

        let failedReconnect = await model.prepareForOfflineReconnect()
        XCTAssertFalse(failedReconnect)
        XCTAssertEqual(model.state, .ready)
        XCTAssertEqual(model.userAnswer, "A newer draft")
        XCTAssertEqual(repository.reviewSessionSnapshot, previous)

        repository.saveReviewSessionError = nil
        let readyToReconnect = await model.prepareForOfflineReconnect()
        XCTAssertTrue(readyToReconnect)
        XCTAssertEqual(repository.reviewSessionSnapshot?.userAnswer, "A newer draft")
    }

    func test_offlineReconnectWaitsForTheInitialSnapshotWrite() async throws {
        let repository = MockReviewSessionRepository()
        repository.mockAssignments = [assignment(stage: 4)]
        let materials = MockStudyMaterialRepository()
        materials.offlineSynonyms = [420: []]
        let model = makeSUT(repository, materials: materials)
        model.setOfflineReviewAuthorization { 60 }
        let gate = StaleArchiveGate()
        repository.beforeSaveReviewSession = { await gate.hold() }
        let load = Task { await model.load() }
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(2))
        while !(await gate.entered), clock.now < deadline { await Task.yield() }
        let saveStarted = await gate.entered
        XCTAssertTrue(saveStarted)
        XCTAssertEqual(model.state, .ready)
        model.userAnswer = "Draft typed during the initial save"
        XCTAssertFalse(model.canReconnectOfflineReviews)
        let interruptedReconnect = await model.prepareForOfflineReconnect()
        XCTAssertFalse(interruptedReconnect)

        await gate.release()
        await load.value
        repository.beforeSaveReviewSession = nil
        XCTAssertTrue(model.canReconnectOfflineReviews)
        let readyToReconnect = await model.prepareForOfflineReconnect()
        XCTAssertTrue(readyToReconnect)
        XCTAssertEqual(repository.reviewSessionSnapshot?.userAnswer, "Draft typed during the initial save")
    }

    private func submitDeniedReview(
        in repository: MockReviewSessionRepository, model first: ReviewSessionViewModel
    ) async -> ReviewMutationSnapshot {
        repository.mockAssignments = [assignment(stage: 4)]
        await first.load()
        let denied = ReviewMutationSnapshot(
            payload: .init(assignmentID: 42, subjectID: 420, subjectType: "kanji",
                           incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0, createdAt: now),
            phase: .retryable, statusMessage: WaniKaniAccessDenial.submitReview.localizedDescription,
            updatedAt: now
        )
        repository.mutationSubmissionResults = [.retryable(denied)]
        for expectedAction in ["Next →", "Send to WaniKani"] {
            first.userAnswer = first.prompt?.questionType == .meaning ? "Study" : "がく"
            await first.submitCurrentAnswer()
            XCTAssertEqual(first.feedbackActionTitle, expectedAction)
            XCTAssertTrue(repository.submitReviewCalls.isEmpty)
            await first.next()
        }
        XCTAssertTrue(first.canContinuePastDeniedReview)
        XCTAssertFalse(first.canContinuePastUnconfirmedReview)
        return denied
    }

    func test_deniedRetryChecksTheLatestAssignmentWithoutLeavingTheReviewScreen() async throws {
        for due in [[assignment(stage: 5)], [assignment(stage: 4, id: 43)], []] {
            let repository = MockReviewSessionRepository()
            let model = makeSUT(repository)
            let denied = await submitDeniedReview(in: repository, model: model)
            let saved = try XCTUnwrap(repository.reviewSessionSnapshot)
            let answers = try XCTUnwrap(repository.pendingReviews[42])

            // A sync can update the local assignment while the same model stays alive.
            repository.mockAssignments = due
            repository.mutationSubmissionResults = [.retryable(denied)]
            await model.retrySubmission()

            XCTAssertEqual(repository.submitReviewCalls.count, 1)
            XCTAssertEqual(repository.reviewMutations[42], denied)
            XCTAssertEqual(repository.pendingReviews[42], answers)
            XCTAssertEqual(repository.reviewSessionSnapshot, saved)
            XCTAssertEqual(model.staleReviewCount, 1)
            XCTAssertTrue(repository.reviewQuarantines.isEmpty)
        }
    }

    func test_deniedRetryWithTheSameIntervalSendsOnlyOnExplicitRetry() async {
        let repository = MockReviewSessionRepository()
        let model = makeSUT(repository)
        let denied = await submitDeniedReview(in: repository, model: model)
        repository.mutationSubmissionResults = [.retryable(denied)]
        repository.error = NetworkError.noConnection
        await model.retrySubmission()
        XCTAssertEqual(repository.submitReviewCalls.count, 1)
        XCTAssertEqual(repository.reviewMutations[42], denied)
        XCTAssertTrue(model.canContinuePastDeniedReview)
        repository.error = nil
        await model.retrySubmission()
        XCTAssertEqual(repository.submitReviewCalls.count, 2)
        XCTAssertEqual(repository.submitReviewCalls.last?.createdAt, denied.payload.createdAt)
        XCTAssertTrue(model.canContinuePastDeniedReview)
    }

    func test_deniedSubmissionCanContinueAfterRelaunchWithoutRetryOrOfflineStudy() async throws {
        let repository = MockReviewSessionRepository()
        let denied = await submitDeniedReview(in: repository, model: makeSUT(repository))
        let original = try XCTUnwrap(repository.reviewSessionSnapshot)
        let resumed = makeSUT(repository)
        await resumed.load()
        XCTAssertEqual(resumed.state, .pendingSubmission(WaniKaniAccessDenial.submitReview.localizedDescription))
        XCTAssertTrue(resumed.canContinuePastDeniedReview)
        XCTAssertFalse(resumed.canContinuePastUnconfirmedReview)
        XCTAssertFalse(resumed.canUndo)
        XCTAssertEqual(repository.submitReviewCalls.count, 1)

        repository.quarantineStaleReviewWorkError = NSError(domain: "Archive", code: 1)
        await resumed.continuePastDeniedReview()
        XCTAssertNotNil(resumed.sessionPersistenceNotice)
        XCTAssertEqual(repository.reviewSessionSnapshot, original)
        XCTAssertEqual(repository.reviewMutations[42], denied)
        XCTAssertTrue(repository.reviewQuarantines.isEmpty)

        repository.quarantineStaleReviewWorkError = nil
        repository.mockAssignments.append(assignment(stage: 4, id: 43))
        repository.beforeQuarantineStaleReviewWork = { await resumed.retrySubmission() }
        await resumed.continuePastDeniedReview()
        repository.beforeQuarantineStaleReviewWork = nil
        XCTAssertEqual(resumed.state, .ready)
        XCTAssertEqual(resumed.currentSubject?.id, 430)
        XCTAssertFalse(resumed.isReviewingOffline)
        XCTAssertTrue(repository.offlineCompletions.isEmpty)
        XCTAssertNil(repository.reviewMutations[42])
        XCTAssertNil(repository.pendingReviews[42])

        let relaunched = makeSUT(repository)
        await relaunched.load()
        await relaunched.loadArchivedReviewWork()
        XCTAssertEqual(relaunched.currentSubject?.id, 430)
        XCTAssertEqual(relaunched.remainingQuestionCount, 2)
        let archive = try XCTUnwrap(relaunched.archivedReviewWork.first)
        let data = try XCTUnwrap(archive.originalSession?.snapshotData)
        XCTAssertEqual(try JSONDecoder().decode(ReviewSessionSnapshot.self, from: data), original)
        XCTAssertEqual(archive.mutations.first?.statusMessage, denied.statusMessage)
        XCTAssertEqual(archive.deferredThrough, assignment(stage: 4).availableAt)
        XCTAssertEqual(repository.submitReviewCalls.count, 1)
    }

    func test_lostSubmissionCanBeSetAsideWithoutRepostingItsInterval() async throws {
        let repository = MockReviewSessionRepository()
        repository.mockAssignments = [assignment(stage: 4)]
        let first = makeSUT(repository)
        await first.load()
        for _ in 0..<2 {
            first.userAnswer = first.prompt?.questionType == .meaning ? "Study" : "がく"
            await first.submitCurrentAnswer()
            repository.submitReviewError = NetworkError.noConnection
            await first.next()
        }
        guard case .reconciliationRequired = first.state else {
            return XCTFail("Expected uncertainty after losing the submission response")
        }
        XCTAssertFalse(first.canContinuePastDeniedReview)
        await first.continuePastDeniedReview()
        XCTAssertTrue(repository.reviewQuarantines.isEmpty)
        let frozen = try XCTUnwrap(repository.reviewMutations[42])
        repository.mockAssignments.append(assignment(stage: 4, id: 43))
        await first.retrySubmission()
        await first.continuePastUnconfirmedReview()

        XCTAssertEqual(first.state, .ready)
        XCTAssertEqual(first.currentSubject?.id, 430)
        XCTAssertEqual(first.remainingQuestionCount, 2)
        XCTAssertEqual(repository.submitReviewCalls.count, 1)
        XCTAssertNil(repository.reviewMutations[42])
        let archive = try XCTUnwrap(repository.reviewQuarantines.first)
        XCTAssertEqual(archive.pendingReviews.first?.updatedAt, frozen.payload.createdAt)
        XCTAssertEqual(archive.mutations.first?.phase, ReviewMutationPhase.reconciliationRequired.rawValue)

        let relaunched = makeSUT(repository)
        await relaunched.load()
        XCTAssertEqual(relaunched.remainingQuestionCount, 2)
        repository.mockAssignments = [assignment(stage: 5)]
        try await repository.clearReviewSession()
        await relaunched.load()
        XCTAssertEqual(relaunched.currentSubject?.id, 420)
        XCTAssertEqual(repository.submitReviewCalls.count, 1)
    }

    func test_uncertainOfflineAnswerWithInconsistentHistoryStillReservesOnlyItsInterval() async throws {
        let source = MockReviewSessionRepository()
        let held = assignment(stage: 4)
        source.mockAssignments = [held]
        let first = makeSUT(source)
        await first.load()
        for index in 0..<2 {
            first.userAnswer = first.prompt?.questionType == .meaning ? "Study" : "がく"
            await first.submitCurrentAnswer()
            if index == 0 { await first.next() }
        }
        let answer = try OfflineReviewCompletion(
            expected: XCTUnwrap(source.reviewSessionSnapshot), pending: XCTUnwrap(source.pendingReviews[held.id]),
            assignmentRevision: held.availableAt, replayOwnerID: "synthetic"
        ).transitioning(to: .unconfirmed)
        XCTAssertTrue(answer.canCheckUnconfirmedReview())
        let bytes = try JSONEncoder().encode(answer)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        var attempts = try XCTUnwrap(json["attempts"] as? [[String: Any]])
        let index = try XCTUnwrap(attempts.indices.first)
        attempts[index]["endingSRSStage"] = 5
        json["attempts"] = attempts
        let uncertain = try JSONDecoder().decode(
            OfflineReviewCompletion.self, from: JSONSerialization.data(withJSONObject: json)
        )
        XCTAssertFalse(uncertain.canCheckUnconfirmedReview())
        let repository = MockReviewSessionRepository()
        repository.offlineCompletions = OfflineReviewCompletion.savedWork(
            [uncertain], ownerID: "synthetic", syncEnabled: true
        )
        repository.mockAssignments = [held, assignment(stage: 4, id: 43)]
        let restored = makeSUT(repository)
        await restored.load()
        XCTAssertEqual(restored.currentSubject?.id, 430)
        XCTAssertEqual(restored.remainingQuestionCount, 2)
        XCTAssertFalse(restored.offersNewSessionForReleasedReviews)

        await restored.loadArchivedReviewWork()
        let retained = try XCTUnwrap(restored.savedOfflineReviewWork.first)
        XCTAssertEqual(retained, uncertain)
        let check = restored.savedWorkCheck(for: retained)
        XCTAssertNil(check)
        XCTAssertEqual(ReviewSavedWorkStatus.offline(
            retained.syncStatus, availability: restored.offlineStudyAvailability, checkAvailable: check != nil
        ), .unconfirmed(canCheck: false))

        try await repository.clearReviewSession()
        repository.mockAssignments = [assignment(stage: 5)]
        let replacement = makeSUT(repository)
        await replacement.load()
        XCTAssertEqual(replacement.currentSubject?.id, 420)
        XCTAssertEqual(repository.offlineCompletions, [uncertain])
        XCTAssertTrue(repository.submitReviewCalls.isEmpty)
        XCTAssertTrue(repository.reviewMutations.isEmpty)
    }

    func test_observedOutageSavesAnInProgressOnlineReviewWithoutSending() async throws {
        let repository = MockReviewSessionRepository()
        repository.mockAssignments = [assignment(stage: 4)]
        let model = makeSUT(repository)
        await model.load()
        for _ in 0..<2 {
            model.userAnswer = model.prompt?.questionType == .meaning ? "Study" : "がく"
            await model.submitCurrentAnswer()
            model.updateOfflineSyncConnection(reachable: false, authorizeCompletionDuringOutage: { { 60 } })
            await model.next()
        }

        XCTAssertEqual(model.state, .complete)
        XCTAssertEqual(repository.offlineCompletions.count, 1)
        XCTAssertTrue(repository.submitReviewCalls.isEmpty)
        XCTAssertTrue(repository.reviewMutations.isEmpty)

        let saved = try XCTUnwrap(repository.offlineCompletions.first)
        repository.offlineCompletions = [saved.transitioning(to: .unconfirmed)]
        repository.allowsFreshOfflineReview = true
        model.updateOfflineSyncConnection(reachable: false)
        _ = await model.checkUnconfirmedOfflineReview(id: saved.id)

        XCTAssertEqual(model.state, .ready)
        XCTAssertEqual(model.currentSubject?.id, saved.interval.subjectID)
        XCTAssertEqual(model.savedOfflineReviewWork.first?.attempts, saved.attempts)
        XCTAssertTrue(repository.submitReviewCalls.isEmpty)
    }

    func test_inheritedUnconfirmedAnswerIsReadOnlyAndFailedCheckDoesNotClaimAServerResponse() async throws {
        let repository = MockReviewSessionRepository()
        repository.mockAssignments = [assignment(stage: 4)]
        let materials = MockStudyMaterialRepository()
        materials.offlineSynonyms = [420: []]
        let first = makeSUT(repository, materials: materials)
        await first.load()
        first.updateOfflineSyncConnection(reachable: false, authorizeCompletionDuringOutage: { { 60 } })
        for index in 0..<2 {
            first.userAnswer = first.prompt?.questionType == .meaning ? "Study" : "がく"
            await first.submitCurrentAnswer()
            if index == 0 { await first.next() }
        }
        let feedback = try XCTUnwrap(repository.reviewSessionSnapshot)
        let pending = try XCTUnwrap(repository.pendingReviews[42])
        await first.next()
        let saved = try XCTUnwrap(repository.offlineCompletions.first).transitioning(to: .unconfirmed)
        repository.offlineCompletions = [saved]

        let restored = makeSUT(repository)
        await restored.loadArchivedReviewWork()
        let inherited = try XCTUnwrap(restored.savedOfflineReviewWork.first)
        XCTAssertEqual(inherited, saved)
        XCTAssertNil(restored.savedWorkCheck(for: inherited))

        // A fresh model never saw this answer move from waiting to unconfirmed.
        let owned = try OfflineReviewCompletion(
            expected: feedback, pending: pending,
            assignmentRevision: pending.updatedAt.addingTimeInterval(-1), replayOwnerID: "synthetic"
        ).transitioning(to: .unconfirmed)
        repository.offlineCompletions = [owned]
        let relaunched = makeSUT(repository)
        await relaunched.loadArchivedReviewWork()
        let retained = try XCTUnwrap(relaunched.savedOfflineReviewWork.first)
        let check = try XCTUnwrap(relaunched.savedWorkCheck(for: retained))
        let message = await check()
        XCTAssertTrue(message.contains("Imiyomi couldn’t tell"))
        XCTAssertFalse(message.contains("WaniKani could not confirm"))
        XCTAssertEqual(repository.offlineCompletions, [owned])
        XCTAssertFalse(relaunched.offersNewSessionForReleasedReviews)
        XCTAssertTrue(repository.submitReviewCalls.isEmpty)

        let onlineOnly = makeSUT(repository, availability: .onlineOnly)
        await onlineOnly.loadArchivedReviewWork()
        XCTAssertEqual(onlineOnly.savedOfflineReviewWork, [owned])
        XCTAssertNil(onlineOnly.savedWorkCheck(for: owned))
    }

    func test_observedOutageGradesTheConfirmedSynonymFromTheLocalCache() async throws {
        let repository = MockReviewSessionRepository()
        repository.mockAssignments = [assignment(stage: 4)]
        let materials = MockStudyMaterialRepository()
        materials.offlineSynonyms = [420: ["Personal mnemonic"]]
        let model = makeSUT(repository, materials: materials)
        await model.load()
        materials.error = NetworkError.noConnection
        model.updateOfflineSyncConnection(reachable: false, authorizeCompletionDuringOutage: { { 60 } })

        for _ in 0..<2 {
            model.userAnswer = model.prompt?.questionType == .meaning ? "Personal mnemonic" : "がく"
            await model.submitCurrentAnswer()
            XCTAssertEqual(model.lastAnswerCorrect, true)
            await model.next()
        }

        let saved = try XCTUnwrap(repository.offlineCompletions.first)
        XCTAssertEqual(saved.payload.incorrectMeaningAnswers, 0)
        XCTAssertTrue(saved.attempts.contains { $0.userAnswer == "Personal mnemonic" && $0.wasCorrect })
        XCTAssertTrue(repository.submitReviewCalls.isEmpty)
    }

    func test_releasedReviewCanStartAFreshSessionAfterRestoringAnActiveDraft() async throws {
        let repository = MockReviewSessionRepository()
        let heldAssignment = assignment(stage: 4)
        let otherAssignment = assignment(stage: 4, id: 43)
        repository.mockAssignments = [heldAssignment]
        let model = makeSUT(repository)
        await model.load()
        model.updateOfflineSyncConnection(reachable: false, authorizeCompletionDuringOutage: { { 60 } })
        for _ in 0..<2 {
            model.userAnswer = model.prompt?.questionType == .meaning ? "Study" : "がく"
            await model.submitCurrentAnswer()
            await model.next()
        }
        let held = try XCTUnwrap(repository.offlineCompletions.first)
        repository.offlineCompletions = [held.transitioning(to: .unconfirmed)]
        repository.allowsFreshOfflineReview = true
        try await repository.clearReviewSession()
        repository.mockAssignments = [heldAssignment, otherAssignment]
        let current = makeSUT(repository)
        await current.load()
        current.userAnswer = "Study"
        await current.persistVisibleSessionFromView()
        _ = await current.checkUnconfirmedOfflineReview(id: held.id)
        XCTAssertEqual(current.currentSubject?.id, 430)
        XCTAssertEqual(current.userAnswer, "Study")

        let restored = makeSUT(repository)
        await restored.load()
        XCTAssertEqual(restored.currentSubject?.id, 430)
        XCTAssertEqual(restored.userAnswer, "Study")
        XCTAssertTrue(restored.offersNewSessionForReleasedReviews)
        restored.updateOfflineSyncConnection(reachable: false, authorizeCompletionDuringOutage: { { 60 } })
        for _ in 0..<2 {
            restored.userAnswer = restored.prompt?.questionType == .meaning ? "Study" : "がく"
            await restored.submitCurrentAnswer()
            await restored.next()
        }
        XCTAssertEqual(restored.state, .complete)
        await restored.startNewSessionForReleasedReviews()
        XCTAssertEqual(restored.currentSubject?.id, 420)
        XCTAssertFalse(restored.offersNewSessionForReleasedReviews)
        XCTAssertTrue(repository.submitReviewCalls.isEmpty)
    }

    func test_offlineCompletionWaitsForAnInFlightSynonymSaveToSettle() async throws {
        let repository = MockReviewSessionRepository()
        repository.mockAssignments = [assignment(stage: 4)]
        let model = makeSUT(repository)
        await model.load()
        model.userAnswer = "Study"
        await model.submitCurrentAnswer()
        await model.next()
        model.userAnswer = "がく"
        await model.submitCurrentAnswer()
        XCTAssertEqual(model.phase, .feedback)

        let gate = StaleArchiveGate()
        let save = Task {
            await model.performStudyMaterialEditorSave {
                await gate.hold()
                return false
            }
        }
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(1))
        while !(await gate.entered), clock.now < deadline { await Task.yield() }
        XCTAssertTrue(model.isStudyMaterialEditorSaving)
        model.updateOfflineSyncConnection(reachable: false, authorizeCompletionDuringOutage: { { 60 } })
        await model.next()
        XCTAssertTrue(repository.offlineCompletions.isEmpty)
        XCTAssertEqual(model.phase, .feedback)

        await gate.release()
        _ = await save.value
        await model.next()

        XCTAssertEqual(repository.offlineCompletions.count, 1)
        XCTAssertTrue(repository.submitReviewCalls.isEmpty)
    }
    private let now = Date(timeIntervalSince1970: 1_790_000_000)

    func test_explicitArchivePreservesOldHalfAndStartsReplacementWithoutReplayingIt() async throws {
        let repository = MockReviewSessionRepository()
        repository.mockAssignments = [assignment(stage: 4)]
        let first = makeSUT(repository)
        await first.load()
        first.userAnswer = "Study"
        await first.submitCurrentAnswer()
        await first.next()
        first.userAnswer = "unfinished reading"
        await first.persistVisibleSessionFromView()
        let original = try XCTUnwrap(repository.reviewSessionSnapshot)
        let pending = try XCTUnwrap(repository.pendingReviews[42])
        repository.mockAssignments = [assignment(stage: 5)]
        let recovered = makeSUT(repository)
        await recovered.load()

        XCTAssertEqual(recovered.staleReviewCount, 1)
        XCTAssertEqual(repository.reviewSessionSnapshot, original)
        XCTAssertEqual(repository.pendingReviews[42], pending)
        await recovered.archiveStaleWorkAndReload()

        XCTAssertEqual(recovered.state, .ready)
        XCTAssertEqual(recovered.phase, .answering)
        XCTAssertEqual(recovered.remainingQuestionCount, 2)
        XCTAssertEqual(recovered.userAnswer, "")
        XCTAssertFalse(recovered.canUndo)
        XCTAssertNil(repository.pendingReviews[42])
        XCTAssertTrue(repository.submitReviewCalls.isEmpty)
        let archive = try XCTUnwrap(recovered.archivedReviewWork.first)
        XCTAssertEqual(archive.pendingReviews.first?.meaningCompleted, true)
        XCTAssertEqual(archive.pendingReviews.first?.readingCompleted, false)
        let evidence = try XCTUnwrap(archive.originalSession)
        XCTAssertEqual(try JSONDecoder().decode(ReviewSessionSnapshot.self, from: evidence.snapshotData), original)
        let draft = try XCTUnwrap(ReviewSavedWorkSession(archive).draftDescription)
        let prompt = try XCTUnwrap(original.currentItem)
        XCTAssertTrue(draft.contains("42"))
        XCTAssertTrue(draft.contains(prompt.questionType))
        XCTAssertTrue(draft.contains("unfinished reading"))
        await recovered.returnToToday()
        let retainedArchives = try await repository.fetchReviewQuarantines()
        XCTAssertEqual(retainedArchives.count, 1)
    }

    func test_failedArchiveAndChangedEvidenceLeaveDurableWorkUntouched() async throws {
        let repository = MockReviewSessionRepository()
        repository.mockAssignments = [assignment(stage: 4)]
        let first = makeSUT(repository)
        await first.load()
        first.userAnswer = "retained draft"
        await first.persistVisibleSessionFromView()
        let original = try XCTUnwrap(repository.reviewSessionSnapshot)
        repository.mockAssignments = []
        let recovered = makeSUT(repository)
        await recovered.load()
        repository.quarantineStaleReviewWorkError = NSError(domain: "Archive", code: 1)
        await recovered.archiveStaleWorkAndReload()
        XCTAssertEqual(repository.reviewSessionSnapshot, original)
        XCTAssertTrue(recovered.archivedReviewWork.isEmpty)
        XCTAssertEqual(recovered.staleReviewCount, 1)
        guard case .failed = recovered.state else { return XCTFail("Archive failure must stay recoverable") }
        repository.quarantineStaleReviewWorkError = nil
        repository.reviewSessionSnapshot = nil
        await recovered.archiveStaleWorkAndReload()
        XCTAssertNil(repository.reviewSessionSnapshot)
        let archivesAfterDrift = try await repository.fetchReviewQuarantines()
        XCTAssertTrue(archivesAfterDrift.isEmpty)
        XCTAssertTrue(repository.submitReviewCalls.isEmpty)
    }

    func test_completePretransportFeedbackCanBeArchivedButNeverSubmittedIntoNewInterval() async throws {
        let repository = MockReviewSessionRepository()
        repository.mockAssignments = [assignment(stage: 4)]
        let first = makeSUT(repository)
        await first.load()
        first.userAnswer = "Study"
        await first.submitCurrentAnswer()
        await first.next()
        first.userAnswer = "がく"
        await first.submitCurrentAnswer()
        XCTAssertTrue(try XCTUnwrap(repository.pendingReviews[42]).isComplete)
        XCTAssertTrue(repository.reviewMutations.isEmpty)
        repository.mockAssignments = [assignment(stage: 5)]
        let recovered = makeSUT(repository)
        await recovered.load()
        XCTAssertEqual(recovered.staleReviewCount, 1)
        await recovered.archiveStaleWorkAndReload()
        XCTAssertEqual(recovered.state, .ready)
        XCTAssertEqual(recovered.remainingQuestionCount, 2)
        XCTAssertNil(repository.pendingReviews[42])
        XCTAssertTrue(repository.submitReviewCalls.isEmpty)
        let archive = try XCTUnwrap(recovered.archivedReviewWork.first)
        XCTAssertEqual(archive.pendingReviews.first?.readingCompleted, true)
        XCTAssertTrue(archive.mutations.isEmpty)
        let saved = ReviewSavedWorkSession(archive)
        XCTAssertEqual(saved.status(for: 42), .prepared)
        XCTAssertEqual(saved.snapshot?.attemptHistory.last?.userAnswer, "がく")
        XCTAssertNil(saved.draftDescription, "The graded answer already appears in the attempt history")

        let original = try XCTUnwrap(archive.originalSession)
        let otherJournal = ReviewRecoveryMutationEvidence(
            assignmentID: 43, version: 1, payloadData: Data(), phase: "prepared", acceptedResultData: nil,
            statusMessage: nil, retryAvailableAt: nil, updatedAt: now
        )
        XCTAssertEqual(ReviewSavedWorkStatus.archived(
            assignmentID: 42, mutations: [otherJournal], pending: archive.pendingReviews, session: saved.snapshot
        ), .unknown)
        let fields = try XCTUnwrap(JSONSerialization.jsonObject(with: original.snapshotData) as? [String: Any])
        for change in [["version": 1], ["undo": NSNull()], ["pendingCommitAssignmentID": 43]] as [[String: Any]] {
            let data = try JSONSerialization.data(withJSONObject: fields.merging(change) { _, new in new })
            let ambiguous = try JSONDecoder().decode(ReviewSessionSnapshot.self, from: data)
            XCTAssertEqual(ReviewSavedWorkStatus.archived(
                assignmentID: 42, mutations: [], pending: archive.pendingReviews, session: ambiguous
            ), .unknown)
        }
    }

    func test_archivingOtherAssignmentPreservesCurrentDraftAndIncludesReplacement() async throws {
        let repository = MockReviewSessionRepository()
        repository.mockAssignments = [assignment(stage: 4), assignment(stage: 4, id: 43)]
        let first = makeSUT(repository)
        await first.load()
        first.userAnswer = "Study"
        await first.submitCurrentAnswer()
        await first.next()
        XCTAssertEqual(first.currentSubject?.id, 430)
        first.userAnswer = "compatible draft"
        await first.persistVisibleSessionFromView()
        let original = try XCTUnwrap(repository.reviewSessionSnapshot)
        repository.mockAssignments = [assignment(stage: 5), assignment(stage: 4, id: 43)]
        let recovered = makeSUT(repository)
        await recovered.load()
        await recovered.archiveStaleWorkAndReload()
        XCTAssertEqual(recovered.state, .ready)
        XCTAssertEqual(recovered.userAnswer, "compatible draft")
        XCTAssertEqual(recovered.currentSubject?.id, 430)
        XCTAssertEqual(repository.reviewSessionSnapshot?.currentItem, original.currentItem)
        let archived = ReviewSavedWorkSession(try XCTUnwrap(recovered.archivedReviewWork.first))
        XCTAssertEqual(archived.archive.selections.map(\.assignmentID), [42])
        XCTAssertEqual(archived.snapshot?.currentItem?.assignmentID, 43)
        XCTAssertEqual(archived.snapshot?.userAnswer, "compatible draft")
        XCTAssertNil(archived.draftDescription)
        XCTAssertEqual(recovered.remainingQuestionCount, 4)
        XCTAssertEqual(Set(repository.reviewSessionSnapshot?.sessionItems.map(\.assignmentID) ?? []), [42, 43])
        XCTAssertTrue(repository.submitReviewCalls.isEmpty)
    }

    func test_replacementAcceptanceDoesNotRewriteArchivedIntervalAttemptsAfterRelaunch() async throws {
        let repository = MockReviewSessionRepository()
        repository.mockAssignments = [assignment(stage: 4)]
        let first = makeSUT(repository)
        await first.load()
        first.userAnswer = "Study"
        await first.submitCurrentAnswer()
        let oldAttempt = try XCTUnwrap(first.attemptHistory.first)
        repository.mockAssignments = [assignment(stage: 5)]
        let recovered = makeSUT(repository)
        await recovered.load()
        await recovered.archiveStaleWorkAndReload()
        let relaunched = makeSUT(repository)
        await relaunched.load()
        for _ in 0..<2 {
            relaunched.userAnswer = relaunched.prompt?.questionType == .meaning ? "Study" : "がく"
            await relaunched.submitCurrentAnswer()
            if let pending = repository.pendingReviews[42], pending.isComplete {
                repository.mockReview = Review(
                    id: 42, object: "review", url: "", dataUpdatedAt: nil,
                    data: ReviewData(
                        createdAt: pending.updatedAt, assignmentID: 42, subjectID: 420,
                        spacedRepetitionSystemID: 1, startingSRSStage: 5, endingSRSStage: 6,
                        incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0
                    )
                )
            }
            await relaunched.next()
        }
        XCTAssertEqual(repository.submitReviewCalls.count, 1)
        let retained = try XCTUnwrap(relaunched.attemptHistory.first { $0.id == oldAttempt.id })
        XCTAssertNil(retained.startingSRSStage)
        XCTAssertNil(retained.endingSRSStage)
        let newAttempts = relaunched.attemptHistory.filter { $0.id != oldAttempt.id }
        XCTAssertEqual(newAttempts.count, 2)
        XCTAssertTrue(newAttempts.allSatisfy { $0.startingSRSStage == 5 && $0.endingSRSStage == 6 })
    }

    func test_replacementsUseConfiguredPriorityWithoutReorderingCompatibleWork() async throws {
        let repository = MockReviewSessionRepository()
        repository.mockAssignments = [assignment(stage: 4), assignment(stage: 3, id: 43)]
        let first = makeSUT(repository, order: .lowerSRSStagesFirst)
        await first.load()
        repository.mockAssignments = [assignment(stage: 7), assignment(stage: 5, id: 43)]
        let recovered = makeSUT(repository, order: .lowerSRSStagesFirst)
        await recovered.load()
        XCTAssertEqual(recovered.staleReviewCount, 2)
        await recovered.archiveStaleWorkAndReload()
        XCTAssertEqual(recovered.state, .ready)
        XCTAssertEqual(recovered.currentSubject?.id, 430)
        XCTAssertEqual(recovered.remainingQuestionCount, 4)
        XCTAssertTrue(repository.submitReviewCalls.isEmpty)
    }

    func test_accountDrainWaitsForArchiveAndClosedOwnerCannotArchiveAgain() async throws {
        let repository = MockReviewSessionRepository()
        repository.mockAssignments = [assignment(stage: 4)]
        let first = makeSUT(repository)
        await first.load()
        repository.mockAssignments = []
        let lifecycle = ReviewSessionEffectLifecycle()
        let recovered = makeSUT(repository, lifecycle: lifecycle)
        await recovered.load()
        let gate = StaleArchiveGate()
        repository.beforeQuarantineStaleReviewWork = { await gate.hold() }
        let action = Task { @MainActor in await recovered.archiveStaleWorkAndReload() }
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(2))
        while !(await gate.entered), clock.now < deadline { await Task.yield() }
        let entered = await gate.entered
        XCTAssertTrue(entered)
        let drain = Task { @MainActor in await recovered.cancelAndDrainAccountEffects() }
        await Task.yield()
        XCTAssertEqual(lifecycle.snapshot().activeEffects[.staleRecovery], 1)
        XCTAssertFalse(lifecycle.snapshot().isDrained)
        await gate.release()
        await action.value
        let drained = await drain.value
        XCTAssertTrue(drained.isDrained)
        XCTAssertEqual(repository.quarantineStaleReviewWorkRequests.count, 1)
        await recovered.archiveStaleWorkAndReload()
        XCTAssertEqual(repository.quarantineStaleReviewWorkRequests.count, 1)
        XCTAssertTrue(repository.submitReviewCalls.isEmpty)
    }

    func test_archiveReadFailureRetainsEvidenceAndRetryClearsTheError() async throws {
        let repository = MockReviewSessionRepository()
        repository.mockAssignments = [assignment(stage: 4)]
        let first = makeSUT(repository)
        await first.load()
        repository.mockAssignments = []
        let recovered = makeSUT(repository)
        await recovered.load()
        await recovered.archiveStaleWorkAndReload()
        let evidence = recovered.archivedReviewWork
        XCTAssertEqual(evidence.count, 1)
        repository.error = NSError(domain: "ArchiveRead", code: 1)
        await recovered.loadArchivedReviewWork()
        XCTAssertNotNil(recovered.archiveReadError)
        XCTAssertEqual(recovered.archivedReviewWork, evidence)
        repository.error = nil
        await recovered.loadArchivedReviewWork()
        XCTAssertNil(recovered.archiveReadError)
        XCTAssertEqual(recovered.archivedReviewWork, evidence)
    }

    private func assignment(stage: Int, id: Int = 42) -> AssignmentSnapshot {
        AssignmentSnapshot(
            id: id, subjectID: id * 10, subjectType: .kanji, srsStage: stage,
            availableAt: now.addingTimeInterval(stage == 4 ? -7200 : -3600),
            unlockedAt: now.addingTimeInterval(-10000), startedAt: now.addingTimeInterval(-10000),
            passedAt: nil, burnedAt: nil, hidden: false
        )
    }

    private func makeSUT(
        _ repository: MockReviewSessionRepository, order: ReviewPresentationOrder = .shuffled,
        lifecycle: ReviewSessionEffectLifecycle? = nil,
        materials: MockStudyMaterialRepository = MockStudyMaterialRepository(),
        availability: OfflineStudyAvailability = .enabled
    ) -> ReviewSessionViewModel {
        let subjects = [420, 430].map { id in SubjectSnapshot(
            id: id, object: "kanji", characters: "学", slug: "study", level: 1,
            meanings: [MeaningSnapshot(meaning: "Study", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "がく", primary: true, acceptedAnswer: true, type: "onyomi")]
        ) }
        let details = MockSubjectDetailRepository()
        details.subjectsByID = Dictionary(uniqueKeysWithValues: subjects.map { ($0.id, $0) })
        let relations = MockSubjectRelationsRepository()
        relations.subjectsByID = details.subjectsByID
        return ReviewSessionViewModel(
            reviewSessionRepository: repository, subjectDetailRepository: details,
            subjectRelationsRepository: relations, studyMaterialRepository: materials,
            settingsRepository: MockStudySettingsRepository(settings: .init(
                autoplayAudio: false, lessonBatchSize: 5, reviewPresentationOrder: order,
                undoButtonEnabled: true, lastSyncDate: nil
            )),
            reviewTTL: 0, shufflesInitialQueue: false, effectLifecycle: lifecycle,
            offlineStudyAvailability: availability, now: { [now] in now }
        )
    }
}

private actor StaleArchiveGate {
    private(set) var entered = false
    private var continuation: CheckedContinuation<Void, Never>?
    private var released = false
    func hold() async {
        entered = true
        guard !released else { return }
        await withCheckedContinuation { continuation = $0 }
    }
    func release() {
        released = true
        continuation?.resume()
        continuation = nil
    }
}
