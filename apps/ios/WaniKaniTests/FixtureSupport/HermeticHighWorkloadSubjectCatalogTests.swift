import Testing
@testable import WaniKaniCore

struct HermeticHighWorkloadSubjectCatalogTests {
    @Test
    func catalogHasDistinctDueAndFutureIdentities() {
        let catalog = HermeticHighWorkloadSubjectCatalog.subjects

        #expect(HermeticHighWorkloadSubjectCatalog.dueSubjectIDs.count == 200)
        #expect(HermeticHighWorkloadSubjectCatalog.futureSubjectIDs.count == 40)
        #expect(catalog.map(\.id) == Array(1_000...1_239))
        #expect(Set(catalog.compactMap(\.characters)).count == 240)
        #expect(Set(catalog.compactMap(\.primaryMeaning)).count == 240)
        #expect(Set(catalog.map(\.slug)).count == 240)
    }

    @Test
    func everySubjectIsExplicitlySyntheticAndMeaningOnly() {
        for subject in HermeticHighWorkloadSubjectCatalog.subjects {
            #expect(subject.object == SubjectType.radical.rawValue)
            #expect(subject.characters == String(subject.id))
            #expect(subject.primaryMeaning == "Fixture \(subject.id)")
            #expect(subject.acceptedMeanings == ["Fixture \(subject.id)"])
            #expect(subject.meaningMnemonic?.contains("not an official WaniKani subject") == true)
            #expect(subject.documentURL == nil)
            #expect(subject.characterImages.isEmpty)
            #expect(subject.readings.isEmpty)
            #expect(subject.pronunciationAudios.isEmpty)
            #expect(subject.componentSubjectIDs.isEmpty)
            #expect(subject.amalgamationSubjectIDs.isEmpty)
            #expect(subject.visuallySimilarSubjectIDs.isEmpty)
            #expect(subject.contextSentences.isEmpty)
            #expect(subject.partsOfSpeech.isEmpty)
        }
    }

    @Test
    func lookupMatchesCatalogAndRejectsOutsideIdentities() {
        for subject in HermeticHighWorkloadSubjectCatalog.subjects {
            #expect(HermeticHighWorkloadSubjectCatalog.subject(forID: subject.id) == subject)
        }
        #expect(HermeticHighWorkloadSubjectCatalog.subject(forID: 999) == nil)
        #expect(HermeticHighWorkloadSubjectCatalog.subject(forID: 1_240) == nil)
    }

    @Test
    func lessonCatalogHasDistinctOrderedIdentitiesOutsideTheReviewCatalog() {
        let lessons = HermeticHighWorkloadSubjectCatalog.lessonSubjects
        let reviewIDs = Set(HermeticHighWorkloadSubjectCatalog.subjects.map(\.id))

        #expect(HermeticHighWorkloadSubjectCatalog.lessonSubjectIDs.count == 80)
        #expect(lessons.map(\.id) == Array(8_000...8_079))
        #expect(Set(lessons.map(\.id)).isDisjoint(with: reviewIDs))
        #expect(Set(lessons.compactMap(\.characters)).count == 80)
        #expect(Set(lessons.compactMap(\.primaryMeaning)).count == 80)
        for lesson in lessons {
            #expect(lesson.catalogState == .inLessons)
            #expect(HermeticHighWorkloadSubjectCatalog.lessonSubject(forID: lesson.id) == lesson)
            #expect(HermeticHighWorkloadSubjectCatalog.subject(forID: lesson.id) == nil)
        }
        #expect(HermeticHighWorkloadSubjectCatalog.lessonSubject(forID: 7_999) == nil)
        #expect(HermeticHighWorkloadSubjectCatalog.lessonSubject(forID: 8_080) == nil)
        #expect(HermeticHighWorkloadSubjectCatalog.lessonSubject(forID: 1_000) == nil)
    }
    @Test
    func referenceRowsStayLockedUnassignedAndReachableBeyondFiveHundred() async throws {
        let references = HermeticHighWorkloadSubjectCatalog.referenceSubjects
        #expect(references.map(\.id) == Array(9_000...9_299))
        #expect(references.allSatisfy { $0.catalogState == .locked && $0.readings.isEmpty })
        for subject in references {
            #expect(subject.primaryMeaning == "Fixture \(subject.id)")
            #expect(HermeticHighWorkloadSubjectCatalog.referenceSubject(forID: subject.id) == subject)
            #expect(HermeticHighWorkloadSubjectCatalog.subject(forID: subject.id) == nil)
            #expect(HermeticHighWorkloadSubjectCatalog.lessonSubject(forID: subject.id) == nil)
        }
        #expect(HermeticHighWorkloadSubjectCatalog.referenceSubject(forID: 8_999) == nil)
        #expect(HermeticHighWorkloadSubjectCatalog.referenceSubject(forID: 9_300) == nil)
        let subjects = HermeticHighWorkloadSubjectCatalog.subjects
            + HermeticHighWorkloadSubjectCatalog.lessonSubjects + references
        let projection = try SubjectSearchProjection(subjects: subjects)
        let paginator = SubjectSearchPaginator()
        var page = try await paginator.page(in: projection, query: "Fixture")
        for _ in 0..<5 {
            let next = try #require(page.pageInfo?.next)
            page = try await paginator.page(in: projection, query: "Fixture", after: next)
        }
        #expect(page.totalCount == 620)
        #expect(page.pageInfo?.offset == 500)
        #expect(page.subjects.first?.id == 9_180)
    }

}
