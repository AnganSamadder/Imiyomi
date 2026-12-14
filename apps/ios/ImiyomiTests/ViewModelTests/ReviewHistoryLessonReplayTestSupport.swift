import Combine
import XCTest
import WaniKaniCore
@testable import WaniKani

@MainActor
final class HistoryLessonReplayRoutingSpy {
    let generation = ReviewSessionEffectGeneration(rawValue: 42)
    private let closureNotifications = PassthroughSubject<Void, Never>()
    var isOpen = true {
        didSet {
            if oldValue && !isOpen { closureNotifications.send() }
        }
    }
    var closeDuringRestore = false
    var closeDuringFactory = false
    var closeDuringObservation = false
    var restoredID: Int?
    var restoreCalls: [[Int]] = []
    var factoryRequests: [LessonContentReplayRequest] = []
    var savedIDs: [Int?] = []
    var savedQueues: [[Int]] = []
    var detailIDs: [Int] = []
    var createdModel: LessonSessionViewModel?
    let repository = MockLessonSessionRepository()
    let studyMaterials = MockStudyMaterialRepository()

    func observeClosure(_ onClosed: @escaping @MainActor () -> Void) -> AnyCancellable {
        if closeDuringObservation { isOpen = false }
        guard isOpen else {
            onClosed()
            return AnyCancellable {}
        }
        return closureNotifications.sink { onClosed() }
    }

    var routing: ReviewHistoryLessonReplayRouting {
        .init(
            generation: generation,
            isGenerationOpen: { [self] in isOpen },
            makeViewModel: { [self] request in
                factoryRequests.append(request)
                let model = LessonSessionViewModel(
                    repository: repository,
                    studyMaterialRepository: studyMaterials,
                    contentReplayRequest: request
                )
                createdModel = model
                if closeDuringFactory { isOpen = false }
                return model
            },
            restoredSubjectID: { [self] ids in
                restoreCalls.append(ids)
                if closeDuringRestore { isOpen = false }
                return restoredID
            },
            savePosition: { [self] id, ids in
                savedIDs.append(id)
                savedQueues.append(ids)
            },
            makeSubjectDetailViewModel: { [self] id in
                detailIDs.append(id)
                return SubjectDetailViewModel(
                    subjectID: id,
                    repository: MockSubjectDetailRepository(),
                    relationsRepository: MockSubjectRelationsRepository(),
                    studyMaterialRepository: studyMaterials,
                    usagePatternRepository: EmptyUsagePatternRepository(),
                    progressRepository: HistoryReplayTestProgressRepository()
                )
            },
            observeGenerationClosure: observeClosure
        )
    }
}

struct HistoryReplayTestProgressRepository: SubjectProgressRepositoryProtocol {
    func fetchAssignment(subjectID: Int) async throws -> AssignmentSnapshot? { nil }
}

actor HeldHistoryReplayStudyMaterialRepository: StudyMaterialRepositoryProtocol {
    private var hasStarted = false
    private var startWaiter: CheckedContinuation<Void, Never>?
    private var fetchWaiter: CheckedContinuation<StudyMaterialSnapshot?, Never>?

    func waitForFetch() async {
        guard !hasStarted else { return }
        await withCheckedContinuation { startWaiter = $0 }
    }

    func fetchStudyMaterial(subjectID: Int) async throws -> StudyMaterialSnapshot? {
        hasStarted = true
        startWaiter?.resume()
        startWaiter = nil
        return await withCheckedContinuation { fetchWaiter = $0 }
    }

    func releaseFetch() {
        fetchWaiter?.resume(returning: StudyMaterialSnapshot(
            subjectID: 101, meaningNote: "Late content", readingNote: nil,
            meaningSynonyms: [], updatedAt: Date(timeIntervalSince1970: 1)
        ))
        fetchWaiter = nil
    }

    func syncStudyMaterials(subjectIDs: [Int]?) async throws {}
    func upsertStudyMaterial(
        subjectID: Int, meaningNote: String?, readingNote: String?, meaningSynonyms: [String]
    ) async throws -> StudyMaterialSnapshot {
        throw CancellationError()
    }
}
