import XCTest
import WaniKaniCore
@testable import WaniKani

actor HistoryReplayHeldDefinitionRepository: SubjectDetailRepositoryProtocol,
    SubjectRelationsRepositoryProtocol, StudyMaterialRepositoryProtocol,
    UsagePatternRepositoryProtocol, SubjectProgressRepositoryProtocol,
    SubjectStatisticsRepositoryProtocol {
    enum Read: Hashable, CaseIterable {
        case subject, material, usage, progress, statistics, relations, sync, write
    }

    private let heldReads: Set<Read>
    private let started: XCTestExpectation
    private let returnsMissingMaterial: Bool
    private var waiters: [Read: [CheckedContinuation<Void, Never>]] = [:]
    private var reads: [Read] = []
    private var released = false

    init(heldReads: Set<Read>, started: XCTestExpectation, returnsMissingMaterial: Bool = false) {
        self.heldReads = heldReads
        self.started = started
        self.returnsMissingMaterial = returnsMissingMaterial
    }

    static func subject(_ id: Int) -> SubjectSnapshot {
        SubjectSnapshot(
            id: id, object: "vocabulary", characters: "字", slug: "definition-\(id)",
            level: 1, meanings: [], readings: [], componentSubjectIDs: [303]
        )
    }

    private func record(_ read: Read) async {
        reads.append(read)
        guard heldReads.contains(read), !released else { return }
        await withCheckedContinuation { continuation in
            waiters[read, default: []].append(continuation)
            started.fulfill()
        }
    }

    func release() {
        released = true
        let pending = waiters.values.flatMap { $0 }
        waiters.removeAll()
        pending.forEach { $0.resume() }
    }

    func recordedReads() -> [Read] { reads }

    func fetchSubjectDetail(id: Int) async throws -> SubjectSnapshot? {
        await record(.subject)
        return Self.subject(id)
    }

    func fetchSubjectDetails(ids: [Int]) async throws -> [SubjectSnapshot] {
        await record(.relations)
        return ids.map(Self.subject)
    }

    func fetchCachedSubjectDetails(ids: [Int]) async throws -> [SubjectSnapshot] {
        try await fetchSubjectDetails(ids: ids)
    }

    func fetchStudyMaterial(subjectID: Int) async throws -> StudyMaterialSnapshot? {
        await record(.material)
        guard !returnsMissingMaterial else { return nil }
        return material(subjectID)
    }

    private func material(_ subjectID: Int) -> StudyMaterialSnapshot {
        StudyMaterialSnapshot(
            subjectID: subjectID, meaningNote: "Held notes", readingNote: nil,
            meaningSynonyms: ["held synonym"], updatedAt: Date(timeIntervalSince1970: 1)
        )
    }

    func syncStudyMaterials(subjectIDs: [Int]?) async throws { await record(.sync) }

    func upsertStudyMaterial(
        subjectID: Int, meaningNote: String?, readingNote: String?, meaningSynonyms: [String]
    ) async throws -> StudyMaterialSnapshot {
        await record(.write)
        return material(subjectID)
    }

    func fetchUsagePatterns(for subject: SubjectSnapshot) async throws -> [UsagePattern] {
        await record(.usage)
        return [UsagePattern(name: "Held usage", combinations: [])]
    }

    func fetchAssignment(subjectID: Int) async throws -> AssignmentSnapshot? {
        await record(.progress)
        return AssignmentSnapshot(
            id: subjectID + 1000, subjectID: subjectID, subjectType: .vocabulary, srsStage: 5,
            availableAt: nil, unlockedAt: nil, startedAt: nil, passedAt: nil, burnedAt: nil,
            hidden: false
        )
    }

    func fetchReviewStatistic(subjectID: Int) async throws -> ReviewStatisticData? {
        await record(.statistics)
        return ReviewStatisticData(
            createdAt: Date(timeIntervalSince1970: 1), subjectID: subjectID, subjectType: .vocabulary,
            meaningCorrect: 3, meaningIncorrect: 1, meaningMaxStreak: 3, meaningCurrentStreak: 3,
            readingCorrect: 3, readingIncorrect: 1, readingMaxStreak: 3, readingCurrentStreak: 3,
            percentageCorrect: 75, hidden: false
        )
    }
}

@MainActor
final class HistoryReplayHeldDefinitionRoute {
    let lifecycle = ReviewSessionEffectLifecycle()
    let repository: HistoryReplayHeldDefinitionRepository
    private(set) var detailIDs: [Int] = []
    private(set) var bookmarkIDs: [Int?] = []

    init(_ repository: HistoryReplayHeldDefinitionRepository) { self.repository = repository }

    func makeDetail(_ id: Int) -> SubjectDetailViewModel {
        SubjectDetailViewModel(
            subjectID: id, repository: repository, relationsRepository: repository,
            studyMaterialRepository: repository, usagePatternRepository: repository,
            progressRepository: repository, statisticsRepository: repository
        )
    }

    func activate(onClosed: @escaping @MainActor () -> Void = {}) throws -> ReviewHistoryLessonReplayPresentation {
        let route = ReviewHistoryLessonReplayRouting(
            generation: ReviewSessionEffectGeneration(rawValue: 0),
            isGenerationOpen: { [self] in lifecycle.isAcceptingEffects },
            makeViewModel: { request in
                LessonSessionViewModel(
                    repository: MockLessonSessionRepository(),
                    studyMaterialRepository: MockStudyMaterialRepository(), contentReplayRequest: request
                )
            },
            restoredSubjectID: { _ in nil },
            savePosition: { [self] id, _ in bookmarkIDs.append(id) },
            makeSubjectDetailViewModel: { [self] id in
                detailIDs.append(id)
                return makeDetail(id)
            },
            observeGenerationClosure: lifecycle.observeClosure
        )
        return try XCTUnwrap(route.activate(
            request: .init(orderedSubjectIDs: [101], subjects: [HistoryReplayHeldDefinitionRepository.subject(101)]),
            onGenerationClosed: onClosed
        ))
    }
}
