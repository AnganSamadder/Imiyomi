import Testing
@testable import WaniKaniCore

struct HermeticActiveAccountFutureSubjectCatalogTests {
    @Test
    func catalogCoversEveryFutureIdentityWithDistinctMeaningOnlyRadicals() {
        let subjects = HermeticActiveAccountFutureSubjectCatalog.subjects

        #expect(subjects.map(\.id) == Array(22...35))
        #expect(Set(subjects.compactMap(\.characters)).count == 14)
        #expect(Set(subjects.map(\.slug)).count == 14)
        #expect(Set(subjects.compactMap(\.primaryMeaning)).count == 14)
        for subject in subjects {
            #expect(subject.object == SubjectType.radical.rawValue)
            #expect(subject.level == 4)
            #expect(subject.acceptedMeanings == ["Future Fixture \(subject.id)"])
            #expect(subject.hasReadings == false)
            #expect(subject.documentURL == nil)
            #expect(subject.pronunciationAudios.isEmpty)
            #expect(subject.componentSubjectIDs.isEmpty)
            #expect(subject.amalgamationSubjectIDs.isEmpty)
            #expect(subject.visuallySimilarSubjectIDs.isEmpty)
        }
    }

    @Test
    func lookupResolvesEveryFutureSubjectButNoDueOrOutsideSubject() {
        for subject in HermeticActiveAccountFutureSubjectCatalog.subjects {
            #expect(HermeticActiveAccountFutureSubjectCatalog.subject(forID: subject.id) == subject)
        }
        #expect(HermeticActiveAccountFutureSubjectCatalog.subject(forID: 21) == nil)
        #expect(HermeticActiveAccountFutureSubjectCatalog.subject(forID: 36) == nil)
    }
}
