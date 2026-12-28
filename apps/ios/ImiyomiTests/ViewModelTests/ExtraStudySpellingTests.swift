import Foundation
import Testing
@testable import WaniKani
@testable import WaniKaniCore

@MainActor
struct ExtraStudySpellingTests {
    @Test func onlyExactAcceptedServerMeaningsOverridePracticeBlocks() {
        let subject = SubjectSnapshot(
            id: 2, object: "vocabulary", characters: "居間", slug: "living-room", level: 1,
            meanings: [
                MeaningSnapshot(meaning: "Lounge", primary: true, acceptedAnswer: true),
                MeaningSnapshot(meaning: "Living Room", primary: false, acceptedAnswer: true),
                MeaningSnapshot(meaning: "Living Rooms", primary: false, acceptedAnswer: false)
            ],
            readings: [],
            auxiliaryMeanings: [
                AuxiliaryMeaning(meaning: "living-room", type: "blacklist"),
                AuxiliaryMeaning(meaning: "Living Rooms", type: "blacklist"),
                AuxiliaryMeaning(meaning: "Parlor", type: "whitelist"),
                AuxiliaryMeaning(meaning: "Parlor", type: "blacklist")
            ]
        )
        let details = ExtraStudySubjectPresentation(subject: subject)
        #expect(details.acceptedAlternativeMeanings == ["Living Room"])
        #expect(details.notAcceptedMeanings == ["Living Rooms", "Parlor"])
        func practice(_ answer: String) -> AnswerChecker.Evaluation {
            AnswerChecker.evaluateExtraStudy(answer, for: subject, questionKind: .meaning)
        }
        let exact = "  LIVING-room. "
        #expect(AnswerChecker.evaluate(exact, for: subject, questionKind: .meaning) == .blacklistedMeaning)
        #expect(practice(exact) == .correct)
        #expect(practice("living rooms") == .blacklistedMeaning)
        #expect(practice("parlor") == .blacklistedMeaning)
        #expect(practice("living rooom") == .meaningWithTypo)
    }

    @Test func typoToleranceIsTheDefaultAndCanBeRestored() async throws {
        let practice = ExtraStudyViewModel(repository: SpellingRepository())
        await practice.load()
        practice.start(mode: .recentLessons)
        let subject = try #require(practice.currentSubject)
        practice.userAnswer = "to enetr"
        #expect(practice.requiresExactSpelling == false)
        practice.submitAnswer()
        #expect(practice.feedback == .correct)
        #expect(practice.completedQuestionCount == 1)

        let strict = ExtraStudyViewModel(repository: SpellingRepository())
        strict.requiresExactSpelling = true
        await strict.load()
        strict.start(mode: .recentLessons)
        strict.userAnswer = practice.userAnswer
        strict.submitAnswer()
        #expect(strict.feedback == .guidance(.checkSpelling))
        #expect(AnswerChecker.evaluate(strict.userAnswer, for: subject, questionKind: .meaning) == .meaningWithTypo)
        strict.continueAfterFeedback()
        strict.requiresExactSpelling = false
        strict.submitAnswer()
        #expect(strict.feedback == .correct)
        #expect(strict.completedQuestionCount == 1)
    }

    @Test func spellingRetryRestoresAnEditableDraftWithoutAwardingCredit() async throws {
        let suite = "ExtraStudySpelling.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = UserDefaultsExtraStudySessionStore(defaults: defaults, key: "practice")
        func makePractice() -> ExtraStudyViewModel {
            ExtraStudyViewModel(
                repository: SpellingRepository(), sessionStore: store,
                spellingPreference: ExtraStudySpellingPreference(defaults: defaults, key: "spelling.a")
            )
        }
        let first = makePractice()
        await first.load()
        first.start(mode: .recentLessons)
        first.userAnswer = "to enetr"
        let original = try #require(defaults.data(forKey: "practice"))
        first.requiresExactSpelling = true
        #expect(defaults.data(forKey: "practice") == original)
        first.submitAnswer()
        first.submitAnswer()
        #expect(store.loadSession()?.feedback == .guidance(.checkSpelling))
        #expect(first.savedSessionProjection?.remainingSubjectCount == 1)

        let resumed = makePractice()
        await resumed.load()
        #expect(resumed.requiresExactSpelling)
        #expect(resumed.feedback == .guidance(.checkSpelling))
        #expect(resumed.completedQuestionCount == 0)
        #expect(resumed.completedSubjectCount == 0)
        resumed.continueAfterFeedback()
        #expect(resumed.userAnswer == "to enetr")
        #expect(resumed.feedback == .none)
        resumed.userAnswer = " TO-ENTER. "
        resumed.submitAnswer()
        #expect(resumed.feedback == .correct)
        #expect(resumed.completedQuestionCount == 1)
        resumed.continueAfterFeedback()
        #expect(resumed.questionType == .reading)
        resumed.requiresExactSpelling = false
        #expect(makePractice().requiresExactSpelling == false)
    }

    @Test func spellingPreferenceIsIsolatedAndCannotBeRecreatedAfterSignOut() throws {
        let suite = "ExtraStudySpelling.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var active = true
        let first = ExtraStudySpellingPreference(defaults: defaults, key: "spelling.a", isCurrentAccount: { active })
        let other = ExtraStudySpellingPreference(defaults: defaults, key: "spelling.b")
        first.isEnabled = true
        #expect(first.isEnabled)
        #expect(other.isEnabled == false)
        active = false
        #expect(first.isEnabled == false)
        defaults.removeObject(forKey: first.key)
        first.isEnabled = true
        #expect(defaults.object(forKey: first.key) == nil)
    }

    @Test(arguments: [false, true])
    func rejectedMeaningOnReadingKeepsTheSamePrompt(exactSpelling: Bool) async throws {
        let practice = ExtraStudyViewModel(repository: SpellingRepository())
        practice.requiresExactSpelling = exactSpelling
        await practice.load()
        practice.start(mode: .recentLessons)
        practice.userAnswer = "To Go In"
        practice.submitAnswer()
        try #require(practice.feedback == .correct)
        practice.continueAfterFeedback()

        practice.userAnswer = "  TO-Enters. "
        practice.submitAnswer()
        #expect(practice.feedback == .guidance(.useReadingNotMeaning))
        #expect(practice.userAnswer == "  TO-Enters. ")
        #expect(practice.completedQuestionCount == 1)
        practice.continueAfterFeedback()
        #expect(practice.questionType == .reading)
        #expect(practice.userAnswer.isEmpty)
        practice.userAnswer = "はいる"
        practice.submitAnswer()
        #expect(practice.feedback == .correct)
        #expect(practice.completedQuestionCount == 2)
    }

    @Test func exactSpellingKeepsExistingMeaningAndReadingRules() async throws {
        let practice = ExtraStudyViewModel(repository: SpellingRepository())
        practice.requiresExactSpelling = true
        await practice.load()
        practice.start(mode: .recentLessons)
        func attempt(_ answer: String, expecting feedback: ExtraStudyViewModel.Feedback) throws {
            practice.userAnswer = answer
            practice.submitAnswer()
            try #require(practice.feedback == feedback)
            practice.continueAfterFeedback()
        }
        try attempt("enter", expecting: .guidance(.includeVerbPrefix))
        try attempt("はいる", expecting: .guidance(.useMeaningNotReading))
        try attempt("to enters", expecting: .incorrect(expected: "To Enter"))
        try attempt("unrelated", expecting: .incorrect(expected: "To Enter"))
        try attempt("to go inn", expecting: .guidance(.checkSpelling))
        #expect(practice.completedQuestionCount == 0)
        try attempt("To Go In", expecting: .correct)
        try attempt("to enter", expecting: .guidance(.useReadingNotMeaning))
        try attempt("はいる1", expecting: .guidance(.useKanaOnly))
        try attempt("はいた", expecting: .incorrect(expected: "はいる"))
        #expect(practice.completedQuestionCount == 1)
        try attempt("ハイル", expecting: .correct)
        #expect(practice.completedMode == .recentLessons)
        #expect(practice.completedQuestionCount == 2)
    }
}

private struct SpellingRepository: ExtraStudyRepositoryProtocol {
    func fetchExtraStudy(now: Date) async throws -> ExtraStudySnapshot {
        let verb = SubjectSnapshot(
            id: 1, object: "vocabulary", characters: "入る", slug: "enter", level: 1,
            meanings: [MeaningSnapshot(meaning: "To Enter", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "はいる", primary: true, acceptedAnswer: true)],
            auxiliaryMeanings: [
                AuxiliaryMeaning(meaning: "To Go In", type: "whitelist"),
                AuxiliaryMeaning(meaning: "To Enters", type: "blacklist")
            ],
            partsOfSpeech: ["godan_verb"]
        )
        return ExtraStudySnapshot(recentLessons: [verb], recentMistakes: [], burnedItems: [])
    }
}
