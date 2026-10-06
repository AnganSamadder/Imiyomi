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
}
