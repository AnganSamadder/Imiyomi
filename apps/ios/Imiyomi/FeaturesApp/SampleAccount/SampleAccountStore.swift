import Foundation
import WaniKaniCore

/// Owned by one visit to the sample. Releasing the store discards all changes.
@MainActor
final class SampleAccountStore {
    private var words = SampleVocabulary.examples(at: Date())
    private var reviews: [RetainedReviewActivity] = []
    private var lessonSession: LessonSessionSnapshot?
    private var materials: [Int: StudyMaterialSnapshot] = [:]
    var studySettings = StudySettingsSnapshot(
        autoplayAudio: false, lessonBatchSize: 5, undoButtonEnabled: true, lastSyncDate: nil
    )

    init() {
        for assignment in assignments {
            if let passedAt = assignment.passedAt {
                recordReview(assignment, at: passedAt)
            }
        }
    }

    var subjects: [SubjectSnapshot] { words.map(\.subject) }
    private var assignments: [AssignmentSnapshot] { words.map(\.assignment) }
    var reviewAssignments: [AssignmentSnapshot] { assignments.filter(\.isAvailableForReview) }

    func finishReview(_ review: ReviewData) throws {
        guard let index = words.firstIndex(where: { $0.assignment.id == review.assignmentID }),
              words[index].assignment.isAvailableForReview,
              words[index].assignment.subjectID == review.subjectID,
              words[index].assignment.srsStage == review.startingSRSStage else {
            throw ReviewMutationError.journalMismatch
        }
        recordReview(words[index].assignment, at: review.createdAt, result: review)
        words[index].advance(at: review.createdAt, to: review.endingSRSStage)
    }

    private func recordReview(_ assignment: AssignmentSnapshot, at date: Date, result: ReviewData? = nil) {
        reviews.append(RetainedReviewActivity(
            assignmentID: assignment.id, subjectID: assignment.subjectID, completedAt: date,
            incorrectMeaningAnswers: result?.incorrectMeaningAnswers ?? 0,
            incorrectReadingAnswers: result?.incorrectReadingAnswers ?? 0
        ))
    }
}

extension SampleAccountStore: DashboardRepositoryProtocol, ProgressRepositoryProtocol, ExtraStudyRepositoryProtocol {
    func fetchDashboardSummary() async throws -> Summary {
        let lessons = assignments.compactMap { assignment -> LessonSummary? in
            guard assignment.isAvailableForLesson, let date = assignment.unlockedAt else { return nil }
            return LessonSummary(availableAt: date, subjectIDs: [assignment.subjectID])
        }
        let scheduled = assignments.compactMap { assignment -> ReviewSummary? in
            guard let date = assignment.availableAt else { return nil }
            return ReviewSummary(availableAt: date, subjectIDs: [assignment.subjectID])
        }.sorted { $0.availableAt < $1.availableAt }
        let now = Date()
        return Summary(
            object: "summary", url: "", dataUpdatedAt: nil,
            data: SummaryData(
                lessons: lessons, reviews: scheduled,
                nextReviewsAt: scheduled.first { $0.availableAt > now }?.availableAt
            )
        )
    }

    func fetchDashboardAssignments() async throws -> [AssignmentSnapshot] { assignments }

    func fetchDashboardProgress(now: Date) async throws -> DashboardProgressSnapshot {
        let calendar = Calendar.current
        let days = Dictionary(grouping: reviews) { calendar.startOfDay(for: $0.completedAt) }
        return DashboardProgressSnapshot(
            currentLevel: 1, currentLevelSubjects: subjects, assignments: assignments,
            dailyReviewCounts: days.mapValues(\.count), now: now, calendar: calendar
        )
    }

    func fetchProgress(now: Date) async throws -> ProgressSnapshot {
        ProgressSnapshot(
            currentLevel: 1, accountStartedAt: assignments.compactMap(\.unlockedAt).min(),
            subjects: subjects, assignments: assignments, retainedReviewActivity: reviews,
            reviewStatistics: [], lastSyncDate: nil, now: now
        )
    }

    func findMixUp(
        _ query: ExtraStudyMixUp, in snapshot: ExtraStudySnapshot
    ) async throws -> ExtraStudyMixUp.Result {
        try query.find(in: subjects, synonyms: materials.mapValues(\.meaningSynonyms))
    }

    func fetchExtraStudy(now: Date) async throws -> ExtraStudySnapshot {
        let window: TimeInterval = 24 * 60 * 60
        var seen = Set<Int>()
        let mistakes = reviews.sorted { $0.completedAt > $1.completedAt }.filter {
            $0.completedAt > now.addingTimeInterval(-window) && $0.completedAt <= now
                && seen.insert($0.subjectID).inserted
                && ($0.incorrectMeaningAnswers > 0 || $0.incorrectReadingAnswers > 0)
        }
        let ids = Set(mistakes.map(\.subjectID))
        return ExtraStudySnapshot(
            recentLessons: words.filter { (1...4).contains($0.assignment.srsStage) }.map(\.subject),
            recentMistakes: subjects.filter { ids.contains($0.id) },
            burnedItems: words.filter { $0.assignment.burnedAt != nil }.map(\.subject),
            recentMistakesValidUntil: mistakes.last?.completedAt.addingTimeInterval(window)
        )
    }
}

extension SampleAccountStore: LessonSessionRepositoryProtocol {
    func fetchLessonQueue() async throws -> [LessonQueueItemSnapshot] {
        let available = try await fetchAvailableLessonQueue()
        if let lessonSession {
            let saved = available.filter { lessonSession.remainingAssignmentIDs.contains($0.assignmentID) }
            if !saved.isEmpty { return saved }
        }
        let allowance = try await fetchDailyLessonAllowance()
        return Array(available.prefix(allowance))
    }

    func fetchAvailableLessonQueue() async throws -> [LessonQueueItemSnapshot] {
        words.filter { $0.assignment.isAvailableForLesson }.map {
            LessonQueueItemSnapshot(assignmentID: $0.assignment.id, subject: $0.subject)
        }
    }

    func fetchDailyLessonAllowance() async throws -> Int {
        let calendar = Calendar.current
        let started = assignments.compactMap(\.startedAt).filter { calendar.isDateInToday($0) }.count
        return max(0, min(max(studySettings.maximumDailyLessons, 0), 100) - started)
    }

    func completeLesson(assignmentID: Int, startedAt: Date) async throws {
        try Task.checkCancellation()
        guard let index = words.firstIndex(where: { $0.assignment.id == assignmentID }) else {
            throw LessonCompletionReconciliationError.unavailable
        }
        guard words[index].assignment.isAvailableForLesson else { return }
        words[index].advance(at: startedAt)
        lessonSession = nil
    }

    func reconcileLessonCompletion(assignmentID: Int) async throws -> LessonCompletionReconciliation {
        guard let assignment = assignments.first(where: { $0.id == assignmentID }) else {
            throw LessonCompletionReconciliationError.unavailable
        }
        return assignment.startedAt == nil ? .confirmedNotStarted : .confirmedStarted
    }

    func fetchRelatedSubjects(ids: [Int]) async throws -> [SubjectSnapshot] {
        try await fetchSubjectDetails(ids: ids)
    }

    func fetchLessonSession() async -> LessonSessionSnapshot? { lessonSession }
    func saveLessonSession(_ session: LessonSessionSnapshot) async { lessonSession = session }
    func clearLessonSession() async { lessonSession = nil }
    func resetLessonSessionPersistence() async throws { lessonSession = nil }
    func fetchStudySettings() async -> StudySettingsSnapshot { studySettings }
}

extension SampleAccountStore: SettingsRepositoryProtocol {
    func loadStudySettings() async -> StudySettingsSnapshot { studySettings }
    func saveStudySettings(_ settings: StudySettingsSnapshot) async { studySettings = settings }
}

extension SampleAccountStore: StudyMaterialRepositoryProtocol {
    private enum MaterialError: Error { case unknownSubject }

    func fetchOfflineReviewSynonyms() async throws -> [Int: [String]] {
        Dictionary(uniqueKeysWithValues: subjects.map { ($0.id, materials[$0.id]?.meaningSynonyms ?? []) })
    }

    func syncStudyMaterials(subjectIDs: [Int]?) async throws {
        // Local edits are already authoritative for every sample subject.
        try Task.checkCancellation()
    }

    func fetchStudyMaterial(subjectID: Int) async throws -> StudyMaterialSnapshot? {
        materials[subjectID]
    }

    func upsertStudyMaterial(
        subjectID: Int, meaningNote: String?, readingNote: String?, meaningSynonyms: [String]
    ) async throws -> StudyMaterialSnapshot {
        try Task.checkCancellation()
        guard subjects.contains(where: { $0.id == subjectID }) else { throw MaterialError.unknownSubject }
        let material = StudyMaterialSnapshot(
            subjectID: subjectID, meaningNote: meaningNote, readingNote: readingNote,
            meaningSynonyms: meaningSynonyms, updatedAt: Date()
        )
        materials[subjectID] = material
        return material
    }
}

extension SampleAccountStore: SubjectCatalogRepositoryProtocol, SubjectDetailRepositoryProtocol,
    SubjectRelationsRepositoryProtocol, SubjectProgressRepositoryProtocol, SearchRepositoryProtocol {
    func fetchSubjects(level: Int?) async throws -> [SubjectSnapshot] {
        guard let level else { return subjects }
        return subjects.filter { $0.level == level }
    }

    func fetchSubjectDetail(id: Int) async throws -> SubjectSnapshot? {
        subjects.first { $0.id == id }
    }

    func fetchSubjectDetails(ids: [Int]) async throws -> [SubjectSnapshot] {
        var available = Dictionary(uniqueKeysWithValues: subjects.map { ($0.id, $0) })
        return ids.compactMap { available.removeValue(forKey: $0) }
    }

    func fetchCachedSubjectDetails(ids: [Int]) async throws -> [SubjectSnapshot] {
        try await fetchSubjectDetails(ids: ids)
    }

    func fetchAssignment(subjectID: Int) async throws -> AssignmentSnapshot? {
        assignments.first { $0.subjectID == subjectID }
    }

    func searchSubjects(query: String) async throws -> [SubjectSnapshot] {
        try SubjectSearchMatcher.results(in: subjects, query: query).subjects
    }
}
