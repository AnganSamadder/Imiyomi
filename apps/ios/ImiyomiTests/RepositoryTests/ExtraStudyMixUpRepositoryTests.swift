import Foundation
import SwiftData
import Testing
@testable import WaniKaniCore

@MainActor
struct ExtraStudyMixUpRepositoryTests {
    private func makeStore() throws -> PersistenceManager {
        let store = PersistenceManager(inMemory: true)
        try store.saveUserOrThrow(user("first"))
        for id in 1...6 {
            let assignment = Assignment(
                id: id, object: "assignment", url: "", dataUpdatedAt: nil,
                data: AssignmentData(
                    createdAt: .now, subjectID: id, subjectType: .kanji,
                    srsStage: id == 1 ? 2 : 6, startedAt: id == 3 ? nil : .now, hidden: id == 4
                )
            )
            store.context.insert(PersistentAssignment(from: assignment))
            let text = ["部", "屋", "山", "川", "空", "海"][id - 1]
            store.context.insert(PersistentSubject(
                id: id, object: "kanji", url: "", dataUpdatedAt: nil, level: id == 5 ? 4 : 1,
                slug: text, documentURL: "", hiddenAt: id == 6 ? .now : nil, characters: text,
                meanings: [.init(meaning: id == 1 ? "Part" : "Roof", primary: true, acceptedAnswer: true)],
                readings: [], meaningMnemonic: nil, meaningHint: nil, readingMnemonic: nil, readingHint: nil
            ))
        }
        try store.save()
        return store
    }

    @Test func readsOnlyLearnedVisibleItemsAndRefusesAReplacedAccount() async throws {
        let store = try makeStore()
        let repository = ExtraStudyRepository(persistenceManager: store)
        let queues = try await repository.fetchExtraStudy(now: .now)
        let prompt = try #require(queues.recentLessons.first)
        #expect(queues.recentLessons.map(\.id) == [1])
        let query = ExtraStudyMixUp(prompt: prompt, answer: "Roof", kind: .meaning)
        guard case let .matches(_, matches) = try await repository.findMixUp(query, in: queues) else {
            Issue.record("Missing an accessible learned item outside Extra Study queues")
            return
        }
        #expect(matches.map(\.id) == [2])
        #expect(matches.first?.answer == "Roof")
        try store.saveUserOrThrow(user("second"))
        await #expect(throws: ExtraStudyReadError.persistenceUnavailable) {
            try await repository.findMixUp(query, in: queues)
        }
    }

    @Test func hiddenAndAlreadyCachedSynonymsCannotCreateOrSuppressPairs() async throws {
        let store = try makeStore()
        // An older cached row has no visibility flag. The incoming material is explicitly hidden.
        store.context.insert(PersistentStudyMaterial(
            subjectID: 1, meaningNote: nil, readingNote: nil, meaningSynonyms: ["Roof"]
        ))
        try store.save()
        try store.saveStudyMaterials([StudyMaterial(
            id: 42, object: "study_material", url: "", dataUpdatedAt: nil,
            data: StudyMaterialData(
                createdAt: nil, subjectID: 2, meaningNote: nil, readingNote: nil,
                meaningSynonyms: ["Ceiling"], hidden: true
            )
        )])
        let repository = ExtraStudyRepository(persistenceManager: store)
        let queues = try await repository.fetchExtraStudy(now: .now)
        let prompt = try #require(queues.recentLessons.first)
        let hidden = ExtraStudyMixUp(prompt: prompt, answer: "Ceiling", kind: .meaning)
        let accepted = ExtraStudyMixUp(prompt: prompt, answer: "Roof", kind: .meaning)
        guard case .noMatch = try await repository.findMixUp(hidden, in: queues),
              case let .matches(_, matches) = try await repository.findMixUp(accepted, in: queues) else {
            Issue.record("Personal material changed which public answers matched")
            return
        }
        #expect(matches.map(\.id) == [2])
        #expect(store.fetchStudyMaterial(subjectID: 1)?.meaningSynonyms == ["Roof"])
        #expect(store.fetchStudyMaterial(subjectID: 2)?.meaningSynonyms == ["Ceiling"])
    }

    @Test func matchedVerbKeepsPrefixGuidanceDuringPractice() async throws {
        let store = PersistenceManager(inMemory: true)
        try store.saveUserOrThrow(user("verbs"))
        for (id, word, meaning) in [(1, "水", "Water"), (2, "入る", "To Enter")] {
            store.context.insert(PersistentAssignment(from: Assignment(
                id: id, object: "assignment", url: "", dataUpdatedAt: nil,
                data: AssignmentData(
                    createdAt: .now, subjectID: id, subjectType: .vocabulary,
                    srsStage: id == 1 ? 2 : 6, startedAt: .now
                )
            )))
            store.context.insert(PersistentSubject(
                id: id, object: "vocabulary", url: "", dataUpdatedAt: nil, level: 1,
                slug: word, documentURL: "", hiddenAt: nil, characters: word,
                meanings: [.init(meaning: meaning, primary: true, acceptedAnswer: true)],
                readings: [], partsOfSpeechJSON: try JSONEncoder().encode([id == 1 ? "noun" : "godan verb"])
            ))
        }
        try store.save()
        let repository = ExtraStudyRepository(persistenceManager: store)
        let queues = try await repository.fetchExtraStudy(now: .now)
        let prompt = try #require(queues.recentLessons.first)
        let query = ExtraStudyMixUp(prompt: prompt, answer: "To Enter", kind: .meaning)
        guard case let .matches(original, matches) = try await repository.findMixUp(query, in: queues) else {
            Issue.record("Expected the learned verb to match")
            return
        }
        let verb = try #require(matches.first)
        var quiz = ExtraStudyMixUp.Quiz(prompt: original, match: verb, query: query)
        quiz.submit("enter")
        #expect(quiz.feedback?.guidance == .includeVerbPrefix)
        quiz.advance()
        #expect(quiz.completed == 0)
        #expect(quiz.current.id == 2)
        quiz.submit("to enter")
        quiz.advance()
        #expect(quiz.completed == 1)
        #expect(quiz.current.id == prompt.id)
    }

    @Test func singleKanjiVocabularyKeepsItsReadingContextAfterRestoration() async throws {
        let store = PersistenceManager(inMemory: true)
        try store.saveUserOrThrow(user("reader"))
        for id in [1, 2] {
            let type: SubjectType = id == 1 ? .vocabulary : .kanji
            store.context.insert(PersistentAssignment(from: Assignment(
                id: id, object: "assignment", url: "", dataUpdatedAt: nil,
                data: AssignmentData(
                    createdAt: .now, subjectID: id, subjectType: type,
                    srsStage: id == 1 ? 2 : 6, startedAt: .now
                )
            )))
            store.context.insert(PersistentSubject(
                id: id, object: type.rawValue, url: "", dataUpdatedAt: nil, level: 1,
                slug: "山", documentURL: "", hiddenAt: nil, characters: "山",
                meanings: [.init(meaning: "Mountain", primary: true, acceptedAnswer: true)],
                readings: [.init(reading: id == 1 ? "やま" : "さん", primary: true, acceptedAnswer: true)],
                meaningMnemonic: nil, meaningHint: nil, readingMnemonic: nil, readingHint: nil,
                componentSubjectIDsJSON: id == 1 ? try JSONEncoder().encode([2]) : nil
            ))
        }
        try store.save()
        let repository = ExtraStudyRepository(persistenceManager: store)
        let queues = try await repository.fetchExtraStudy(now: .now)
        let fresh = try #require(queues.recentLessons.first)
        let restored = ExtraStudySessionSubject(subject: fresh).subject
        #expect(fresh.componentSubjectIDs == [2])
        #expect(restored.componentSubjectIDs.isEmpty)
        for prompt in [fresh, restored] {
            let query = ExtraStudyMixUp(prompt: prompt, answer: "サン", kind: .reading)
            guard case .belongsToPrompt = try await repository.findMixUp(query, in: queues) else {
                Issue.record("A valid kanji reading became a vocabulary mix-up")
                return
            }
        }
    }

    private func user(_ id: String) -> User {
        User(
            id: id, username: id, level: 4, profileURL: "", startedAt: .now,
            subscription: Subscription(active: false, type: .free, maxLevelGranted: 3),
            preferences: Preferences(
                defaultVoiceActorID: 1, lessonsAutoplayAudio: false, lessonsBatchSize: 3,
                lessonsPresentationOrder: "ascending", reviewsAutoplayAudio: false, reviewsDisplaySRSIndicator: true,
                extraStudyAutoplayAudio: false, reviewsPresentationOrder: "random"
            )
        )
    }
}
