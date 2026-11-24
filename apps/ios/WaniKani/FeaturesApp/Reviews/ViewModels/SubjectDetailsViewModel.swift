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
    @Published private(set) var studyMaterialEditor: SubjectDetailViewModel?
    @Published private(set) var isLoading = false
    @Published private(set) var isSaving = false

    private unowned let reviewViewModel: ReviewSessionViewModel
    private var studyMaterialObservation: AnyCancellable?

    init(subject: SubjectSnapshot, reviewViewModel: ReviewSessionViewModel) {
        self.subject = subject
        self.reviewViewModel = reviewViewModel
    }

    func load(
        isAllowed: @escaping @MainActor () -> Bool = { true },
        makeStudyMaterialEditor: (@MainActor (Int) -> SubjectDetailViewModel)? = nil
    ) async {
        guard isAllowed(), !Task.isCancelled else { return }
        if studyMaterialEditor == nil, let makeStudyMaterialEditor {
            let editor = makeStudyMaterialEditor(subject.id)
            studyMaterialEditor = editor
            studyMaterialObservation = editor.$studyMaterial.sink { [weak self] material in
                guard isAllowed() else { return }
                self?.acceptConfirmedStudyMaterial(material)
            }
        }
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
        async let studyTask: Void = loadStudyMaterial(isAllowed: isAllowed)

        let loadedComponents = await componentsTask
        let loadedAmalgamations = await amalgamationsTask
        let loadedSimilar = await similarTask
        await studyTask
        guard isAllowed(), !Task.isCancelled else { return }
        relatedComponents = loadedComponents
        relatedAmalgamations = loadedAmalgamations
        visuallySimilar = loadedSimilar
    }

    private func loadStudyMaterial(isAllowed: @MainActor () -> Bool) async {
        if let studyMaterialEditor {
            if studyMaterialEditor.state == .idle {
                await reloadStudyMaterialEditor(isAllowed: isAllowed)
            }
        } else {
            let material = await reviewViewModel.fetchStudyMaterial(subjectID: subject.id)
            guard isAllowed(), !Task.isCancelled else { return }
            acceptConfirmedStudyMaterial(material)
        }
    }

    func reloadStudyMaterialEditor(isAllowed: @MainActor () -> Bool) async {
        guard let editor = studyMaterialEditor, isAllowed(), !Task.isCancelled else { return }
        await reviewViewModel.performStudyMaterialEditorRead {
            _ = await editor.loadStudyMaterialEditor(isAllowed: isAllowed)
        }
    }

    private func acceptConfirmedStudyMaterial(_ material: StudyMaterialSnapshot?) {
        guard material == nil || material?.subjectID == subject.id else { return }
        studyMaterial = material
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
