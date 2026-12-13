import Foundation
import Testing
@testable import WaniKaniCore
@testable import WaniKani

@MainActor
struct ReviewDetailsPronunciationTests {
    @Test(arguments: [false, true], [false, true])
    func test_detailsAudio_meaningAndReadingFeedback_allowsManualAudioWithoutChangingAutoplay(
        readingQuestion: Bool,
        correctAnswer: Bool
    ) async throws {
        let questionType: ReviewSessionViewModel.QuestionType = readingQuestion ? .reading : .meaning
        let context = Context(questionType: questionType)
        let viewModel = context.makeViewModel()
        await viewModel.load()
        try #require(viewModel.prompt?.questionType == questionType)
        #expect(viewModel.isDetailsPronunciationAudioAvailable == false)

        viewModel.userAnswer = correctAnswer
            ? (readingQuestion ? "へや" : "Room")
            : (readingQuestion ? "ほか" : "unrelated")
        await viewModel.submitCurrentAnswer()

        try #require(viewModel.phase == .feedback)
        #expect(viewModel.lastAnswerCorrect == correctAnswer)
        #expect(viewModel.isDetailsPronunciationAudioAvailable)
        #expect(viewModel.shouldAutoplayAudio)
        #expect(viewModel.isPronunciationAudioAvailable == (readingQuestion && correctAnswer))
        #expect((viewModel.pronunciationAudioURL != nil) == (readingQuestion && correctAnswer))
    }

    @Test(arguments: [false, true])
    func test_detailsAudio_missingOrUnsupportedRecordings_keepsAudioHidden(unsupportedOnly: Bool) async throws {
        let audios = unsupportedOnly
            ? [PronunciationAudio(url: "file:///tmp/review-room.ogg", contentType: "audio/ogg")]
            : []
        let context = Context(audios: audios)
        let viewModel = context.makeViewModel()
        await viewModel.load()
        viewModel.userAnswer = "Room"
        await viewModel.submitCurrentAnswer()

        try #require(viewModel.phase == .feedback)
        #expect(viewModel.isDetailsPronunciationAudioAvailable == false)
    }

    @Test
    func test_detailsAudio_rateLimitedSession_keepsPresentationEffectsBlocked() async throws {
        let context = Context()
        let viewModel = context.makeViewModel()
        await viewModel.load()
        viewModel.userAnswer = "Room"
        await viewModel.submitCurrentAnswer()
        try #require(viewModel.isDetailsPronunciationAudioAvailable)
        context.repository.error = NetworkError.rateLimited(retryAfter: 3)

        await viewModel.load()

        #expect(viewModel.retrySecondsRemaining(at: context.now) == 3)
        #expect(viewModel.presentationEffectsAllowed == false)
        #expect(viewModel.isDetailsPronunciationAudioAvailable == false)
    }

    enum PitchCondition: CaseIterable, Sendable {
        case cold, cached, slow, failed, metered
    }

    private func makePitchProvider(
        _ condition: PitchCondition, held: HeldPitchSource, attempts: PitchLoadProbe, transfers: PitchLoadProbe
    ) -> PitchAccentProvider {
        PitchAccentProvider(sourceLoader: {
            try await PitchAccentProvider.loadDictionary(
                revision: String(repeating: "b", count: 40), directory: nil
            ) { request in
                await attempts.didStart()
                if condition == .metered, !request.allowsExpensiveNetworkAccess {
                    throw URLError(.dataNotAllowed)
                }
                await transfers.didStart()
                if condition == .failed { throw URLError(.timedOut) }
                if condition == .slow { _ = await held.load() }
                return ["部屋:へや": [2]]
            }
        })
    }

    @Test(arguments: PitchCondition.allCases)
    func reviewGradesIndependentlyOfPitchPreparation(condition: PitchCondition) async throws {
        let held = HeldPitchSource()
        let attempts = PitchLoadProbe()
        let transfers = PitchLoadProbe()
        let pitch = makePitchProvider(condition, held: held, attempts: attempts, transfers: transfers)
        let manager = LinguisticEnrichmentManager(pitchAccentProvider: pitch) { _ in
            Issue.record("Vocabulary has no stroke diagram.")
            return nil
        }
        var pending: Task<Bool, Never>?
        switch condition {
        case .cold:
            break
        case .cached:
            #expect(await pitch.prepare())
        case .failed, .metered:
            #expect(await pitch.prepare() == false)
        case .slow:
            pending = Task { await pitch.prepare() }
            await held.waitUntilStarted()
        }

        let review = Context().makeViewModel()
        let start = ContinuousClock.now
        await review.load()
        let firstCard = start.duration(to: .now)
        let subject = try #require(review.currentSubject)
        #expect(review.prompt?.questionType == .meaning)
        let enrichment = SubjectEnrichmentViewModel()
        await enrichment.load(subject: subject, provider: manager)
        let detail = try #require(enrichment.values[subject.id])
        #expect(detail.pitchPatterns.isEmpty == (condition != .cached))
        for answer in ["R", "Ro", "Roo", "Room"] { review.userAnswer = answer }
        await review.submitCurrentAnswer()
        let graded = start.duration(to: .now)
        #expect(review.phase == .feedback)
        #expect(review.lastAnswerCorrect == true)
        #expect(await attempts.callCount == (condition == .cold ? 0 : 1))
        let downloads = await transfers.callCount
        #expect(downloads == (condition == .cold || condition == .metered ? 0 : 1))
        print("Synthetic pitch \(condition) first card \(firstCard), graded \(graded), downloads \(downloads)")
        if let pending {
            await held.release()
            #expect(await pending.value, "The card should grade before the held download times out.")
        }
    }

    @MainActor
    private struct Context {
        let now = Date(timeIntervalSince1970: 4_500)
        let repository = MockReviewSessionRepository()
        let subjects = MockSubjectDetailRepository()
        let relations = MockSubjectRelationsRepository()
        let materials = MockStudyMaterialRepository()

        init(
            questionType: ReviewSessionViewModel.QuestionType = .meaning,
            audios: [PronunciationAudio] = [
                PronunciationAudio(url: "file:///tmp/review-room.wav", contentType: "audio/wav")
            ]
        ) {
            let assignment = AssignmentSnapshot(
                id: 4_501, subjectID: 4_502, subjectType: .vocabulary, srsStage: 1,
                availableAt: now, unlockedAt: now, startedAt: now,
                passedAt: nil, burnedAt: nil, hidden: false
            )
            let subject = SubjectSnapshot(
                id: assignment.subjectID, object: "vocabulary", characters: "部屋",
                slug: "room", level: 1,
                meanings: [MeaningSnapshot(meaning: "Room", primary: true, acceptedAnswer: true)],
                readings: [ReadingSnapshot(reading: "へや", primary: true, acceptedAnswer: true)],
                pronunciationAudios: audios
            )
            repository.mockAssignments = [assignment]
            repository.pendingReviews[assignment.id] = PendingReviewSnapshot(
                assignmentID: assignment.id, subjectID: subject.id, subjectType: "vocabulary",
                hasReadings: true, meaningCompleted: questionType == .reading,
                readingCompleted: questionType == .meaning,
                incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0, updatedAt: now
            )
            subjects.subjectsByID[subject.id] = subject
            relations.subjectsByID[subject.id] = subject
        }

        func makeViewModel() -> ReviewSessionViewModel {
            let settings = MockStudySettingsRepository(settings: StudySettingsSnapshot(
                pronunciationVoicePreference: .random, lessonAudioAutoplay: false,
                reviewAudioAutoplay: true, extraStudyAudioAutoplay: false,
                lessonBatchSize: 5, undoButtonEnabled: true, lastSyncDate: nil
            ))
            return ReviewSessionViewModel(
                reviewSessionRepository: repository, subjectDetailRepository: subjects,
                subjectRelationsRepository: relations, studyMaterialRepository: materials,
                settingsRepository: settings, reviewTTL: 5, now: { self.now }
            )
        }
    }
}

@MainActor
struct SubjectEnrichmentNavigationTests {
    @Test func kanjiStillGetsItsDiagramWithoutDownloadingPitchData() async {
        let pitch = PitchAccentProvider(sourceLoader: {
            Issue.record("Study must never start pitch preparation.")
            return [:]
        })
        let manager = LinguisticEnrichmentManager(pitchAccentProvider: pitch) { character in
            #expect(character == "所")
            return "<svg/>"
        }
        let detail = await manager.enrich(subject: makeSubject())
        #expect(detail.pitchPatterns.isEmpty)
        #expect(detail.strokeOrderSVG == "<svg/>")
    }

    @Test func cancelledRequestCanRetryBeforeOldProviderReturns() async {
        let provider = NavigationHeldEnrichmentProvider()
        let model = SubjectEnrichmentViewModel()
        let subject = makeSubject()
        let old = Task { await model.load(subject: subject, provider: provider) }
        await provider.waitForRequest(1)
        old.cancel()
        let replacement = Task { await model.load(subject: subject, provider: provider) }
        await provider.waitForRequest(2)
        provider.complete(2, svg: "replacement")
        await replacement.value
        #expect(model.values[151]?.strokeOrderSVG == "replacement")
        provider.complete(1, svg: "stale")
        await old.value
        #expect(model.values[151]?.strokeOrderSVG == "replacement")
    }

    @Test func cancelledEmptyResultDoesNotSuppressReturnRetry() async {
        let provider = NavigationHeldEnrichmentProvider()
        let model = SubjectEnrichmentViewModel()
        let subject = makeSubject()
        let old = Task { await model.load(subject: subject, provider: provider) }
        await provider.waitForRequest(1)
        old.cancel()
        provider.complete(1, svg: nil)
        await old.value
        #expect(model.values[151] == nil)
        let retry = Task { await model.load(subject: subject, provider: provider) }
        await provider.waitForRequest(2)
        provider.complete(2, svg: "retried")
        await retry.value
        #expect(model.values[151]?.strokeOrderSVG == "retried")
    }

    @Test func revokedPresentationDoesNotPublishEnrichment() async {
        let provider = NavigationHeldEnrichmentProvider()
        let model = SubjectEnrichmentViewModel()
        let subject = makeSubject()
        var allowed = true
        let request = Task { await model.load(subject: subject, provider: provider, isAllowed: { allowed }) }
        await provider.waitForRequest(1)
        allowed = false
        provider.complete(1, svg: "revoked")
        await request.value
        #expect(model.values[151] == nil)
    }

    private func makeSubject() -> SubjectSnapshot {
        SubjectSnapshot(
            id: 151, object: "kanji", characters: "所", slug: "place", level: 3,
            meanings: [MeaningSnapshot(meaning: "Place", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "ところ", primary: true, acceptedAnswer: true)]
        )
    }

}

@MainActor
private final class NavigationHeldEnrichmentProvider: LinguisticEnrichmentProviding {
    private var requests: [Int: CheckedContinuation<EnrichedDetail, Never>] = [:]
    private var waiters: [Int: CheckedContinuation<Void, Never>] = [:]
    private var requestCount = 0

    func waitForRequest(_ number: Int) async {
        if requests[number] == nil { await withCheckedContinuation { waiters[number] = $0 } }
    }

    func complete(_ number: Int, svg: String?) {
        requests.removeValue(forKey: number)?.resume(returning: EnrichedDetail(pitchPatterns: [], strokeOrderSVG: svg))
    }

    func enrich(subject: SubjectSnapshot) async -> EnrichedDetail {
        requestCount += 1
        let number = requestCount
        return await withCheckedContinuation { continuation in
            requests[number] = continuation
            waiters.removeValue(forKey: number)?.resume()
        }
    }
}
