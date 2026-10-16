import Foundation
import Combine
import WaniKaniCore

@MainActor
final class SubjectDetailsViewModel: ObservableObject {
    @Published private(set) var subject: SubjectSnapshot
    @Published private(set) var relatedComponents: [SubjectSnapshot] = []
    @Published private(set) var relatedAmalgamations: [SubjectSnapshot] = []
    @Published private(set) var visuallySimilar: [SubjectSnapshot] = []
    @Published private(set) var studyMaterial: StudyMaterialSnapshot?
    @Published private(set) var isLoading = false
    @Published private(set) var isSaving = false

    private unowned let reviewViewModel: ReviewSessionViewModel

    init(subject: SubjectSnapshot, reviewViewModel: ReviewSessionViewModel) {
        self.subject = subject
        self.reviewViewModel = reviewViewModel
    }

    func load(isAllowed: @MainActor () -> Bool = { true }) async {
        guard isAllowed(), !Task.isCancelled else { return }
        isLoading = true
        defer { isLoading = false }

        let refreshed = await reviewViewModel.fetchSubjectDetail(id: subject.id)
        guard isAllowed(), !Task.isCancelled else { return }
        if let refreshed {
            subject = refreshed
        }

        async let componentsTask = reviewViewModel.fetchRelatedSubjects(ids: subject.componentSubjectIDs)
        async let amalgamationsTask = reviewViewModel.fetchRelatedSubjects(ids: subject.amalgamationSubjectIDs)
        async let similarTask = reviewViewModel.fetchRelatedSubjects(ids: subject.visuallySimilarSubjectIDs)
        async let studyTask = reviewViewModel.fetchStudyMaterial(subjectID: subject.id)

        let loadedComponents = await componentsTask
        let loadedAmalgamations = await amalgamationsTask
        let loadedSimilar = await similarTask
        let loadedStudyMaterial = await studyTask
        guard isAllowed(), !Task.isCancelled else { return }
        relatedComponents = loadedComponents
        relatedAmalgamations = loadedAmalgamations
        visuallySimilar = loadedSimilar
        studyMaterial = loadedStudyMaterial
    }

    func refreshStudyMaterial(isAllowed: @MainActor () -> Bool) async {
        guard isAllowed(), !Task.isCancelled else { return }
        let loaded = await reviewViewModel.fetchStudyMaterial(subjectID: subject.id)
        guard isAllowed(), !Task.isCancelled else { return }
        studyMaterial = loaded
    }

    func saveStudyMaterial(
        meaningNote: String?,
        readingNote: String?,
        meaningSynonyms: [String],
        isAllowed: @MainActor () -> Bool = { true }
    ) async {
        guard isAllowed(), !Task.isCancelled else { return }
        let previous = studyMaterial
        studyMaterial = StudyMaterialSnapshot(
            subjectID: subject.id,
            meaningNote: meaningNote,
            readingNote: readingNote,
            meaningSynonyms: meaningSynonyms,
            updatedAt: Date()
        )
        isSaving = true
        defer { isSaving = false }

        let result = await reviewViewModel.saveStudyMaterial(
            subjectID: subject.id,
            meaningNote: meaningNote,
            readingNote: readingNote,
            meaningSynonyms: meaningSynonyms
        )
        guard isAllowed(), !Task.isCancelled else {
            studyMaterial = previous
            return
        }
        studyMaterial = result ?? previous
    }
}
