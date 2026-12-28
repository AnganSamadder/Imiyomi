import Foundation
import Testing
@testable import WaniKani
@testable import WaniKaniCore

struct ExtraStudyMixUpTests {
    private let part = subject(10, "部", "Part", "ぶ", auxiliary: [.init(meaning: "Club", type: "whitelist")])
    private let roof = subject(11, "屋", "Roof", "おく")

    @Test func exactMeaningsRespectGradingPrecedenceAndKeepAmbiguousItemsDistinct() throws {
        let blocked = subject(12, "家", "Home", "いえ", auxiliary: [.init(meaning: "Roof", type: "blacklist")])
        let alternate = subject(13, "屋根", "Rooftop", "やね", auxiliary: [.init(meaning: "Roof", type: "whitelist")])
        var locked = subject(14, "上", "Roof", "うえ")
        locked.catalogState = .inLessons
        let query = ExtraStudyMixUp(prompt: part, answer: "  ROOF. ", kind: .meaning)
        let catalog = [part, locked, alternate, blocked, roof, roof]
        let result = try query.find(in: catalog)
        guard case let .matches(_, alternatives) = result else {
            Issue.record("Expected the two distinct learned items accepting Roof")
            return
        }
        #expect(alternatives.map(\.id) == [11, 13])
        #expect(alternatives.map(\.answer) == ["Roof", "Roof"])
        guard case .belongsToPrompt = try ExtraStudyMixUp(prompt: part, answer: "club", kind: .meaning)
                .find(in: [subject(15, "会", "Club", "かい")]),
              case .noMatch = try ExtraStudyMixUp(prompt: part, answer: "rooff", kind: .meaning).find(in: catalog),
              case .noMatch = try ExtraStudyMixUp(prompt: part, answer: "おく", kind: .meaning).find(in: catalog)
        else { Issue.record("An accepted answer, spelling approximation or other side became a mix-up"); return }
    }

    @Test func acceptedServerMeaningWinsAContradictionButAnAuxiliaryMeaningDoesNot() throws {
        let server = subject(17, "屋根", "Roof", "やね", auxiliary: [.init(meaning: "roof.", type: "blacklist")])
        let conflict = subject(18, "家", "House", "いえ", auxiliary: [
            .init(meaning: "Roof", type: "whitelist"), .init(meaning: "roof.", type: "blacklist")
        ])
        let query = ExtraStudyMixUp(prompt: part, answer: "roof", kind: .meaning)
        guard case let .matches(_, alternatives) = try query.find(in: [part, conflict, server]) else {
            Issue.record("The accepted server meaning must be available for practice")
            return
        }
        #expect(alternatives.map(\.id) == [server.id])
        #expect(alternatives.map(\.answer) == ["Roof"])
    }

    @Test func quizUsesBuiltInAnswersAndAcceptsOfficialAlternatives() throws {
        let query = ExtraStudyMixUp(prompt: part, answer: "roof", kind: .meaning)
        guard case let .matches(original, matches) = try query.find(in: [part, roof]) else {
            Issue.record("Expected a pair for an accepted meaning")
            return
        }
        let match = try #require(matches.first)
        #expect(match.answer == "Roof")
        var quiz = ExtraStudyMixUp.Quiz(prompt: original, match: match, query: query)
        for (synonym, accepted) in [("ceiling", "roof"), ("section", "club")] {
            quiz.submit(synonym)
            #expect(quiz.feedback?.evaluation == .incorrect)
            quiz.advance()
            quiz.submit(accepted)
            #expect(quiz.feedback?.isCorrect == true)
            quiz.advance()
        }
        #expect(quiz.completed == 2)
    }

    @MainActor
    @Test func exactSpellingAppliesToLookupAndBothPracticeQuestions() async throws {
        let suite = "MixUpSpelling.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let preference = ExtraStudySpellingPreference(defaults: defaults, key: "spelling")
        let store = MixUpStore()
        let near = subject(16, "港", "Port", "みなと")
        let typo = ExtraStudyMixUp(prompt: part, answer: "port", kind: .meaning, requiresExactSpelling: true)
        guard case .belongsToPrompt = try typo.find(in: [near]) else {
            Issue.record("A spelling hint should take precedence over another item's exact meaning")
            return
        }
        let repository = MixUpRepository(items: [part, roof, near])
        func makePractice() -> ExtraStudyViewModel {
            ExtraStudyViewModel(repository: repository, sessionStore: store, spellingPreference: preference)
        }

        let study = makePractice()
        await study.load()
        study.start(mode: .recentLessons)
        study.requiresExactSpelling = true
        study.userAnswer = "port"
        study.submitAnswer()
        #expect(study.feedback == .guidance(.checkSpelling))
        #expect(study.mixUpQuery == nil)
        study.continueAfterFeedback()
        #expect(study.userAnswer == "port")
        study.userAnswer = "roof"
        study.submitAnswer()
        let saved = try #require(store.session)

        let resumed = makePractice()
        await resumed.load()
        let writes = store.writes
        let strict = try #require(resumed.mixUpQuery)
        guard case let .matches(original, matches) = try await resumed.findMixUp(strict) else {
            Issue.record("Expected a pair for the restored wrong answer")
            return
        }
        let match = try #require(matches.first)
        var quiz = ExtraStudyMixUp.Quiz(prompt: original, match: match, query: strict)
        for (index, typo, correction) in [(0, "rooff", "roof"), (1, "port", "club")] {
            quiz.submit(typo)
            #expect(quiz.feedback?.guidance == .checkSpelling)
            #expect(quiz.feedback?.keepsDraft == true)
            quiz.advance()
            #expect(quiz.completed == index)
            quiz.submit(correction)
            quiz.advance()
        }
        #expect(quiz.completed == 2)
        #expect(store.writes == writes)
        #expect(store.session == saved)
        #expect(resumed.feedback == .incorrect(expected: "Part"))
        #expect(resumed.completedQuestionCount == 0)

        resumed.continueAfterFeedback()
        resumed.requiresExactSpelling = false
        resumed.userAnswer = "roof"
        resumed.submitAnswer()
        let normal = try #require(resumed.mixUpQuery)
        await #expect(throws: CancellationError.self) { try await resumed.findMixUp(strict) }
        var tolerant = ExtraStudyMixUp.Quiz(prompt: original, match: match, query: normal)
        tolerant.submit("rooff")
        #expect(tolerant.feedback?.evaluation == .meaningWithTypo)
        tolerant.advance()
        #expect(tolerant.completed == 1)
    }

    @Test func rejectedAndAlternateReadingsNeverBecomePracticePairs() throws {
        let alternate = SubjectSnapshot(
            id: 15, object: "kanji", characters: "奥", slug: "interior", level: 2,
            meanings: [.init(meaning: "Interior", primary: true, acceptedAnswer: true)],
            readings: [
                .init(reading: "おう", primary: true, acceptedAnswer: true),
                .init(reading: "おく", primary: false, acceptedAnswer: false)
            ]
        )
        let rejected = ExtraStudyMixUp(prompt: part, answer: "おく", kind: .reading)
        let knownAlternate = ExtraStudyMixUp(prompt: alternate, answer: "おく", kind: .reading)
        guard case .noMatch = try rejected.find(in: [alternate]),
              case .belongsToPrompt = try knownAlternate.find(in: [roof]) else {
            Issue.record("A rejected reading or a guidance answer started a quiz")
            return
        }
    }

    @Test func rejectedMeaningOnReadingGivesGuidanceInsteadOfAMixUp() throws {
        let room = subject(16, "室", "Room", "しつ", auxiliary: [.init(meaning: "House", type: "blacklist")])
        let collision = SubjectSnapshot(
            id: 17, object: "vocabulary", characters: "法施", slug: "法施", level: 1,
            meanings: [.init(meaning: "Teaching", primary: true, acceptedAnswer: true)],
            readings: [.init(reading: "ほうせ", primary: true, acceptedAnswer: true)]
        )
        let query = ExtraStudyMixUp(prompt: part, answer: "しつ", kind: .reading)
        guard case let .matches(original, matches) = try query.find(in: [room]) else {
            Issue.record("Expected an exact reading match")
            return
        }
        let match = try #require(matches.first)
        var quiz = ExtraStudyMixUp.Quiz(prompt: original, match: match, query: query)
        for answer in ["House", "ほうせ", "ホウセ"] {
            let lookup = ExtraStudyMixUp(prompt: room, answer: answer, kind: .reading)
            guard case .belongsToPrompt = try lookup.find(in: [collision]) else {
                Issue.record("A hint must take precedence over a different item's reading")
                return
            }
            quiz.submit(answer)
            #expect(quiz.feedback?.guidance == .useReadingNotMeaning)
            quiz.advance()
            #expect(quiz.completed == 0)
            #expect(quiz.current.id == room.id)
        }
        quiz.submit("しつ")
        quiz.advance()
        #expect(quiz.completed == 1)
        #expect(quiz.current.id == part.id)
    }

    @Test func readingFeedbackFinalizesTrailingNOnlyForGradedAnswers() throws {
        let mountain = subject(18, "山", "Mountain", "さん")
        let three = SubjectSnapshot(
            id: 19, object: "kanji", characters: "三", slug: "three", level: 1,
            meanings: [.init(meaning: "Three", primary: true, acceptedAnswer: true)],
            readings: [.init(reading: "さん", primary: true, acceptedAnswer: true, type: "onyomi")]
        )
        let query = ExtraStudyMixUp(prompt: part, answer: "さん", kind: .reading)
        guard case let .matches(original, choices) = try query.find(in: [mountain, three]) else {
            Issue.record("Expected both readings")
            return
        }
        try #require(choices.count == 2)
        for (match, draft, final) in [(choices[0], "さn", "さん"), (choices[1], "サn", "サン")] {
            var quiz = ExtraStudyMixUp.Quiz(prompt: original, match: match, query: query)
            quiz.submit("1" + draft)
            #expect(quiz.feedback?.guidance == .useKanaOnly)
            #expect(quiz.feedback?.submittedAnswer == "1" + draft)
            #expect(quiz.feedback?.keepsDraft == true)
            quiz.advance()
            quiz.submit(draft)
            #expect(quiz.feedback?.isCorrect == true)
            #expect(quiz.feedback?.submittedAnswer == final)
            quiz.advance()
            quiz.submit("さn")
            #expect(quiz.feedback?.evaluation == .incorrect)
            #expect(quiz.feedback?.submittedAnswer == "さん")
        }
    }

    @Test func readingQuizAcceptsKanaAndRetriesOnlyTheFailedSide() throws {
        let query = ExtraStudyMixUp(prompt: part, answer: "オク", kind: .reading)
        guard case let .matches(original, matches) = try query.find(in: [part, roof]) else {
            Issue.record("Katakana should match the accepted hiragana reading")
            return
        }
        let match = try #require(matches.first)
        var quiz = ExtraStudyMixUp.Quiz(prompt: original, match: match, query: query)
        quiz.submit("roof")
        #expect(quiz.feedback?.evaluation == .meaningEnteredForReading)
        quiz.submit("おく")
        quiz.advance()
        #expect(quiz.completed == 0)
        #expect(quiz.current.id == roof.id)
        quiz.submit("おく")
        quiz.advance()
        #expect(quiz.completed == 1)
        #expect(quiz.current.id == part.id)
        quiz.submit("ブ")
        quiz.advance()
        quiz.submit("ブ")
        quiz.advance()
        #expect(quiz.completed == 2)
        #expect(quiz.feedback == nil)
    }

    @MainActor
    @Test func repeatedPairsAreBidirectionalSeparateByKindAndResetWithTheSession() async throws {
        let store = MixUpStore()
        let repository = MixUpRepository(items: [part, roof])
        let study = ExtraStudyViewModel(repository: repository, sessionStore: store)
        await study.load()
        study.start(mode: .recentLessons)
        func submit(_ answer: String) {
            study.userAnswer = answer
            study.submitAnswer()
        }

        submit("roof")
        let first = try #require(study.mixUpQuery)
        let writes = store.writes
        _ = try await study.findMixUp(first)
        _ = try await study.findMixUp(first)
        #expect(study.mixUpHistory.count(first, matchID: roof.id) == 1)
        #expect(store.writes == writes)
        await study.load()
        _ = try await study.findMixUp(first)
        #expect(study.mixUpHistory.count(first, matchID: roof.id) == 1)
        study.continueAfterFeedback()
        submit("part")
        study.continueAfterFeedback()
        submit("おく")
        let reading = try #require(study.mixUpQuery)
        _ = try await study.findMixUp(reading)
        #expect(study.mixUpHistory.count(reading, matchID: roof.id) == 1)
        study.continueAfterFeedback()
        submit("ぶ")
        study.continueAfterFeedback()
        submit("part")
        let reverse = try #require(study.mixUpQuery)
        _ = try await study.findMixUp(reverse)
        #expect(study.mixUpHistory.count(reverse, matchID: part.id) == 2)
        #expect(study.mixUpHistory.count(reading, matchID: roof.id) == 1)

        let restored = ExtraStudyViewModel(repository: repository, sessionStore: store)
        await restored.load()
        #expect(restored.mixUpQuery == reverse)
        #expect(restored.mixUpHistory.count(reverse, matchID: part.id) == 0)
        study.requestEndSession()
        study.discardSession()
        study.start(mode: .recentLessons)
        submit("roof")
        let next = try #require(study.mixUpQuery)
        _ = try await study.findMixUp(next)
        #expect(study.mixUpHistory.count(first, matchID: roof.id) == 1)
    }

    @MainActor
    @Test func ambiguousPairsCountOneChoicePerGradedMistakeAndPrioritizeRepeats() async throws {
        let other = subject(13, "屋根", "Rooftop", "やね", auxiliary: [.init(meaning: "Roof", type: "whitelist")])
        let study = ExtraStudyViewModel(repository: MixUpRepository(items: [part, roof, other]))
        await study.load()
        study.start(mode: .recentLessons)
        study.userAnswer = "roof"
        study.submitAnswer()
        let query = try #require(study.mixUpQuery)
        guard case let .matches(_, choices) = try await study.findMixUp(query) else {
            Issue.record("Expected multiple matches")
            return
        }
        try #require(choices.map(\.id) == [roof.id, other.id])
        #expect(study.mixUpHistory.count(query, matchID: roof.id) == 0)
        #expect(study.mixUpHistory.count(query, matchID: other.id) == 0)
        let firstID = study.mixUpHistory.mistakeID
        #expect(study.selectMixUp(choices[1], for: query, mistakeID: firstID))
        #expect(study.selectMixUp(choices[1], for: query, mistakeID: firstID))
        #expect(study.selectMixUp(choices[0], for: query, mistakeID: firstID))
        #expect(study.mixUpHistory.count(query, matchID: other.id) == 1)
        #expect(study.mixUpHistory.count(query, matchID: roof.id) == 0)
        #expect(study.mixUpHistory.ranked(choices, for: query).first?.id == roof.id)

        study.continueAfterFeedback()
        study.userAnswer = "roof"
        study.submitAnswer()
        _ = try await study.findMixUp(query)
        #expect(!study.selectMixUp(choices[0], for: query, mistakeID: firstID))
        #expect(study.mixUpHistory.count(query, matchID: other.id) == 1)
        #expect(study.selectMixUp(choices[1], for: query, mistakeID: study.mixUpHistory.mistakeID))
        #expect(study.mixUpHistory.count(query, matchID: other.id) == 2)
        #expect(study.mixUpHistory.ranked(choices, for: query).map(\.id) == [other.id, roof.id])
    }

    @MainActor
    @Test func practicePreservesSavedFeedbackAndRevokesLookupAfterRetry() async throws {
        let store = MixUpStore()
        let repository = MixUpRepository(items: [part, roof])
        let study = ExtraStudyViewModel(repository: repository, sessionStore: store)
        await study.load()
        study.start(mode: .recentLessons)
        study.userAnswer = "roof"
        #expect(study.mixUpQuery == nil)
        study.submitAnswer()
        let query = try #require(study.mixUpQuery)
        let saved = try #require(store.session)
        let writes = store.writes
        guard case let .matches(original, matches) = try await study.findMixUp(query) else {
            Issue.record("Expected a pair")
            return
        }
        let match = try #require(matches.first)
        var quiz = ExtraStudyMixUp.Quiz(prompt: original, match: match, query: query)
        for answer in ["part", "roof", "part"] {
            quiz.submit(answer)
            quiz.advance()
        }
        #expect(quiz.completed == 2)
        #expect(store.writes == writes)
        #expect(store.session == saved)
        #expect(study.completedQuestionCount == 0)
        let restored = ExtraStudyViewModel(repository: repository, sessionStore: store)
        await restored.load()
        #expect(restored.mixUpQuery == query)
        #expect(restored.feedback == .incorrect(expected: "Part"))
        restored.continueAfterFeedback()
        #expect(restored.mixUpQuery == nil)
        await #expect(throws: CancellationError.self) { try await restored.findMixUp(query) }
        restored.userAnswer = "club"
        restored.submitAnswer()
        #expect(restored.feedback == .correct)
        #expect(restored.mixUpQuery == nil)
        restored.continueAfterFeedback()
        restored.userAnswer = "オク"
        restored.submitAnswer()
        #expect(restored.mixUpQuery?.kind == .reading)
    }
}

private func subject(
    _ id: Int, _ text: String, _ meaning: String, _ reading: String, auxiliary: [AuxiliaryMeaning] = []
) -> SubjectSnapshot {
    SubjectSnapshot(
        id: id, object: "kanji", characters: text, slug: meaning, level: 1,
        meanings: [.init(meaning: meaning, primary: true, acceptedAnswer: true)],
        readings: [.init(reading: reading, primary: true, acceptedAnswer: true)],
        auxiliaryMeanings: auxiliary
    )
}

private struct MixUpRepository: ExtraStudyRepositoryProtocol {
    let items: [SubjectSnapshot]

    func fetchExtraStudy(now: Date) async throws -> ExtraStudySnapshot {
        ExtraStudySnapshot(recentLessons: items, recentMistakes: [], burnedItems: [])
    }
}

@MainActor
private final class MixUpStore: ExtraStudySessionStoring {
    var session: ExtraStudySessionSnapshot?
    var writes = 0

    func loadSession() -> ExtraStudySessionSnapshot? { session }
    func saveSession(_ session: ExtraStudySessionSnapshot) {
        self.session = session
        writes += 1
    }
    func clearSession() { session = nil }
}
