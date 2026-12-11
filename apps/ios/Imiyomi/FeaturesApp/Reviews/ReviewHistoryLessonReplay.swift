import Combine
import Foundation
import WaniKaniCore

/// Uses the same retained, newest-first snapshots that History displays. It does
/// not resolve display-only cooldown rows or consult another subject catalog.
@MainActor
enum ReviewHistoryLessonReplayPolicy {
    enum Decision: Equatable {
        case hidden
        case unavailable
        case available(LessonContentReplayRequest)
    }

    static func decision(
        records: [ReviewSessionViewModel.ReviewAttemptRecord],
        presentationEffectsAllowed: Bool,
        isComplete: Bool,
        isGenerationOpen: Bool
    ) -> Decision {
        guard isGenerationOpen,
              presentationEffectsAllowed || isComplete,
              !records.isEmpty else { return .hidden }

        var seen: Set<Int> = []
        let subjects = records.reversed().compactMap { record -> SubjectSnapshot? in
            guard seen.insert(record.subject.id).inserted else { return nil }
            return record.subject
        }
        guard supports(subjects) else { return .unavailable }

        return .available(LessonContentReplayRequest(
            orderedSubjectIDs: subjects.map(\.id),
            subjects: subjects
        ))
    }

    static func supports(_ subjects: [SubjectSnapshot]) -> Bool {
        subjects.allSatisfy {
            ["radical", "kanji", "vocabulary", "kana_vocabulary"].contains($0.object)
        }
    }
}

/// Root binds this route to one Review account generation. The predicate must
/// check lifecycle closure as well as coordinator identity: a closing scope can
/// remain the active scope while its effects drain.
@MainActor
struct ReviewHistoryLessonReplayRouting {
    let generation: ReviewSessionEffectGeneration
    let isGenerationOpen: () -> Bool
    let makeViewModel: (LessonContentReplayRequest) -> LessonSessionViewModel
    let restoredSubjectID: ([Int]) -> Int?
    let savePosition: (Int?, [Int]) -> Void
    let makeSubjectDetailViewModel: (Int) -> SubjectDetailViewModel
    let observeGenerationClosure: (@escaping @MainActor () -> Void) -> AnyCancellable

    func activate(
        request: LessonContentReplayRequest,
        onGenerationClosed: @escaping @MainActor () -> Void = {}
    ) -> ReviewHistoryLessonReplayPresentation? {
        guard isGenerationOpen() else { return nil }
        let orderedSubjects = request.orderedSubjects
        guard !orderedSubjects.isEmpty,
              ReviewHistoryLessonReplayPolicy.supports(orderedSubjects) else { return nil }
        let orderedSubjectIDs = orderedSubjects.map(\.id)
        let restoredID = restoredSubjectID(orderedSubjectIDs)
        guard isGenerationOpen() else { return nil }
        let viewModel = makeViewModel(LessonContentReplayRequest(
            orderedSubjectIDs: orderedSubjectIDs,
            subjects: orderedSubjects,
            restoredSubjectID: restoredID
        ))
        guard isGenerationOpen() else {
            viewModel.retire()
            return nil
        }
        let presentation = ReviewHistoryLessonReplayPresentation(
            orderedSubjectIDs: orderedSubjectIDs,
            viewModel: viewModel,
            routing: self,
            onGenerationClosed: onGenerationClosed
        )
        guard presentation.isActive else {
            presentation.retire()
            return nil
        }
        return presentation
    }
}

@MainActor
final class ReviewHistoryLessonReplayPresentation: Identifiable {
    let id = UUID()
    let orderedSubjectIDs: [Int]
    let viewModel: LessonSessionViewModel
    let generation: ReviewSessionEffectGeneration
    private let routing: ReviewHistoryLessonReplayRouting
    private var definitions: [WeakDefinition] = []
    private var closureObservation: AnyCancellable?
    private var onGenerationClosed: (@MainActor () -> Void)?
    private(set) var isRetired = false

    fileprivate init(
        orderedSubjectIDs: [Int],
        viewModel: LessonSessionViewModel,
        routing: ReviewHistoryLessonReplayRouting,
        onGenerationClosed: @escaping @MainActor () -> Void
    ) {
        self.orderedSubjectIDs = orderedSubjectIDs
        self.viewModel = viewModel
        self.routing = routing
        self.onGenerationClosed = onGenerationClosed
        generation = routing.generation
        let observation = routing.observeGenerationClosure { [weak self] in
            guard let self, !self.isRetired else { return }
            let onClosed = self.onGenerationClosed
            self.retire()
            onClosed?()
        }
        if isRetired {
            observation.cancel()
        } else {
            closureObservation = observation
        }
    }

    var isActive: Bool { !isRetired && routing.isGenerationOpen() }

    func savePosition(_ subjectID: Int?) {
        guard isActive else { return }
        routing.savePosition(subjectID, orderedSubjectIDs)
    }

    func makeSubjectDetailViewModel(_ subjectID: Int) -> SubjectDetailViewModel {
        guard isActive else {
            // Lesson and recursive definition factories have a nonoptional return
            // contract. A late SwiftUI destination evaluation gets only local,
            // unavailable content, never a factory bound to a replacement account.
            return HistoryReplayUnavailableContent.makeViewModel(subjectID: subjectID)
        }
        let definition = routing.makeSubjectDetailViewModel(subjectID)
        // The factory can synchronously close the lifecycle before returning.
        guard isActive else {
            definition.retire()
            return definition
        }
        definitions.removeAll { $0.value == nil }
        definitions.append(WeakDefinition(value: definition))
        return definition
    }

    func retire() {
        guard !isRetired else { return }
        isRetired = true
        closureObservation?.cancel()
        closureObservation = nil
        onGenerationClosed = nil
        viewModel.retire()
        let liveDefinitions = definitions.compactMap(\.value)
        definitions.removeAll()
        liveDefinitions.forEach { $0.retire() }
    }

    private struct WeakDefinition {
        weak var value: SubjectDetailViewModel?
    }
}

private struct HistoryReplayUnavailableContent: SubjectDetailRepositoryProtocol,
    SubjectRelationsRepositoryProtocol, StudyMaterialRepositoryProtocol,
    SubjectProgressRepositoryProtocol {
    @MainActor
    static func makeViewModel(subjectID: Int) -> SubjectDetailViewModel {
        let repository = Self()
        return SubjectDetailViewModel(
            subjectID: subjectID,
            repository: repository,
            relationsRepository: repository,
            studyMaterialRepository: repository,
            usagePatternRepository: EmptyUsagePatternRepository(),
            progressRepository: repository
        )
    }

    func fetchSubjectDetail(id: Int) async throws -> SubjectSnapshot? { nil }
    func fetchSubjectDetails(ids: [Int]) async throws -> [SubjectSnapshot] { [] }
    func fetchCachedSubjectDetails(ids: [Int]) async throws -> [SubjectSnapshot] { [] }
    func syncStudyMaterials(subjectIDs: [Int]?) async throws {}
    func fetchStudyMaterial(subjectID: Int) async throws -> StudyMaterialSnapshot? { nil }
    func fetchAssignment(subjectID: Int) async throws -> AssignmentSnapshot? { nil }
    func upsertStudyMaterial(
        subjectID: Int,
        meaningNote: String?,
        readingNote: String?,
        meaningSynonyms: [String]
    ) async throws -> StudyMaterialSnapshot {
        throw CancellationError()
    }
}
