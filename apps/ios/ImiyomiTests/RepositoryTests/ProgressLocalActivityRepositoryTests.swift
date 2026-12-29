import Foundation
import SwiftData
import Testing
@testable import WaniKaniCore

// Production-component contract tests: run in the OS network-deny child lane
// without fixture-root selectors. All dependencies below are explicitly local.
@MainActor
struct ProgressLocalActivityRepositoryTests {
    @Test("Progress includes a retained accepted review when remote history is empty")
    func retainedAcceptedReviewSurvivesEmptyRemoteHistory() async throws {
        let suiteName = "ProgressLocalActivityRepositoryTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let persistence = PersistenceManager(inMemory: true)
        let completedAt = Date(timeIntervalSince1970: 1_791_300_000)
        try seedAcceptedReview(in: persistence, completedAt: completedAt)

        // Establish that the accepted event really reached the local journal.
        let day = Calendar.current.startOfDay(for: completedAt)
        let localCounts = persistence.fetchDailyReviewCounts(
            from: completedAt.addingTimeInterval(-1),
            to: completedAt.addingTimeInterval(1)
        )
        try #require(localCounts[day] == 1)

        let snapshot = try await makeRepository(persistence: persistence, defaults: defaults)
            .fetchProgress(now: completedAt.addingTimeInterval(1))

        #expect(snapshot.activityByDay[day]?.reviews == 1)
        #expect(snapshot.summary(for: .today).completed == 1)
        #expect(snapshot.summary(for: .today).correctPercentage == 50)
        #expect(snapshot.daysStudied == 1)
    }

    @Test("Repository reconstruction retains accepted activity without counting pending mutations")
    func reconstructionCountsCommittedHistoryOnly() async throws {
        let suiteName = "ProgressLocalActivityRepositoryTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let persistence = PersistenceManager(inMemory: true)
        let completedAt = Date(timeIntervalSince1970: 1_791_300_000)
        try seedAcceptedReview(in: persistence, completedAt: completedAt)
        let prepared = ReviewMutationSnapshot.prepared(
            pendingPayload(assignmentID: 43, completedAt: completedAt),
            updatedAt: completedAt
        )
        let unknown = ReviewMutationSnapshot.prepared(
            pendingPayload(assignmentID: 44, completedAt: completedAt),
            updatedAt: completedAt
        ).transitioning(
            to: .reconciliationRequired,
            statusMessage: "Synthetic response lost",
            updatedAt: completedAt
        )
        try persistence.saveReviewMutation(prepared)
        try persistence.saveReviewMutation(unknown)
        let pendingMutations = try persistence.fetchReviewMutations()
        try #require(pendingMutations.count == 2)

        let original = try await makeRepository(persistence: persistence, defaults: defaults)
            .fetchProgress(now: completedAt.addingTimeInterval(1))
        // This reconstructs the repository over the same isolated store, not a
        // disk-store or operating-system process relaunch.
        let reconstructed = try await makeRepository(persistence: persistence, defaults: defaults)
            .fetchProgress(now: completedAt.addingTimeInterval(1))

        #expect(original.summary(for: .today).completed == 1)
        #expect(reconstructed.summary(for: .today).completed == 1)
        #expect(reconstructed.activityByDay == original.activityByDay)
        #expect(try persistence.fetchReviewMutation(assignmentID: 43) == prepared)
        #expect(try persistence.fetchReviewMutation(assignmentID: 44) == unknown)
    }

    @Test("Progress reads supported statistics without requesting deprecated review history")
    func supportedStatisticsRemainIndependentOfRetainedActivity() async throws {
        let suiteName = "ProgressLocalActivityRepositoryTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let persistence = PersistenceManager(inMemory: true)
        let completedAt = Date(timeIntervalSince1970: 1_791_300_000)
        try seedAcceptedReview(in: persistence, completedAt: completedAt)
        let transport = StatisticsOnlyProgressTransport()
        let syncedAt = completedAt.addingTimeInterval(-120)
        let preferences = PreferencesManager(userDefaults: defaults)
        preferences.lastSyncDate = syncedAt

        let snapshot = try await ProgressRepository(
            api: WaniKaniAPI(networkClient: transport, apiToken: "synthetic-local-contract-token"),
            persistenceManager: persistence,
            preferencesManager: preferences
        ).fetchProgress(now: completedAt.addingTimeInterval(1))

        #expect(await transport.paths == ["/review_statistics"])
        #expect(snapshot.criticalItems.map(\.subject.id) == [420])
        #expect(snapshot.hasReviewStatisticHistory)
        #expect(snapshot.summary(for: .today).completed == 1)
        #expect(snapshot.activityCoverage == .retainedLocalHistory)
        #expect(snapshot.lastSyncDate == syncedAt)
    }

    @Test("A hidden subject loses practice eligibility even with a stale visible assignment and statistic")
    func hiddenSubjectRevokesPractice() async throws {
        let persistence = PersistenceManager(inMemory: true)
        let now = Date(timeIntervalSince1970: 1_791_300_000)
        try seedAcceptedReview(in: persistence, completedAt: now)
        try persistence.saveAssignmentsOrThrow([
            Assignment(id: 42, object: "assignment", url: "synthetic", dataUpdatedAt: now,
                       data: AssignmentData(createdAt: now, subjectID: 420, subjectType: .radical,
                                            srsStage: 1, unlockedAt: now, startedAt: now))
        ])
        let statistics = [ReviewStatisticData(
            createdAt: now, subjectID: 420, subjectType: .radical, meaningCorrect: 1, meaningIncorrect: 2,
            meaningMaxStreak: 1, meaningCurrentStreak: 0, readingCorrect: 0, readingIncorrect: 0,
            readingMaxStreak: 0, readingCurrentStreak: 0, percentageCorrect: 33, hidden: false
        )]
        let before = try await persistence.fetchProgressSnapshot(
            reviewStatistics: statistics, lastSyncDate: nil, now: now
        )
        try #require(before.criticalItems.first?.practiceMisses?.meaning == 2)

        let subject = try #require(persistence.fetchSubject(id: 420))
        subject.hiddenAt = now
        try persistence.save()
        let after = try await persistence.fetchProgressSnapshot(
            reviewStatistics: statistics, lastSyncDate: nil, now: now
        )
        #expect(after.criticalItems.map(\.id) == [420])
        #expect(after.criticalItems.first?.practiceMisses == nil)
        #expect(after.assignments == before.assignments)
        #expect(after.levels == before.levels)
        #expect(after.periodSummaries == before.periodSummaries)
    }

    @Test("Missing question shape withholds only the affected period's accuracy", arguments: [false, true])
    func unknownQuestionShapePreservesCounts(unknownIsCurrent: Bool) async throws {
        let suiteName = "ProgressLocalActivityRepositoryTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let persistence = PersistenceManager(inMemory: true)
        let today = Date(timeIntervalSince1970: 1_791_300_000)
        let yesterday = try #require(Calendar.current.date(byAdding: .day, value: -1, to: today))
        try seedAcceptedReview(in: persistence, completedAt: unknownIsCurrent ? yesterday : today)
        try persistence.saveSubmittedReview(review(
            subjectID: 999,
            completedAt: unknownIsCurrent ? today : yesterday
        ))

        let snapshot = try await makeRepository(persistence: persistence, defaults: defaults)
            .fetchProgress(now: today.addingTimeInterval(1))
        let summary = snapshot.summary(for: .today)

        #expect(summary.completed == 1)
        #expect(summary.previousCompleted == 1)
        #expect(summary.correctPercentage == (unknownIsCurrent ? nil : 50))
        #expect(summary.previousCorrectPercentage == (unknownIsCurrent ? 50 : nil))
        #expect(snapshot.activityByDay[Calendar.current.startOfDay(for: today)]?.reviews == 1)
        #expect(snapshot.summary(for: .allTime).completed == 2)
        #expect(snapshot.summary(for: .allTime).correctPercentage == nil)
    }

    @Test("Known question shapes use their actual meaning and reading questions", arguments: [
        SubjectType.kanaVocabulary, .kanji, .vocabulary
    ])
    func knownQuestionShapesHaveMeaningfulAccuracy(type: SubjectType) {
        let completedAt = Date(timeIntervalSince1970: 1_791_300_000)
        let snapshot = ProgressSnapshot(
            currentLevel: nil,
            accountStartedAt: nil,
            subjects: [SubjectSnapshot(
                id: 42,
                object: type.rawValue,
                characters: "字",
                slug: "synthetic-subject",
                level: 1,
                meanings: [],
                readings: []
            )],
            assignments: [],
            retainedReviewActivity: [RetainedReviewActivity(
                assignmentID: 43,
                subjectID: 42,
                completedAt: completedAt,
                incorrectMeaningAnswers: 1,
                incorrectReadingAnswers: 0
            )],
            reviewStatistics: [],
            lastSyncDate: nil,
            now: completedAt.addingTimeInterval(1)
        )

        #expect(snapshot.summary(for: .today).completed == 1)
        #expect(snapshot.summary(for: .today).correctPercentage == (type == .kanaVocabulary ? 50 : 67))
    }

    @Test("A checked retained-history failure remains an error rather than zero activity")
    func checkedHistoryFailurePropagates() async throws {
        let suiteName = "ProgressLocalActivityRepositoryTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let persistence = PersistenceManager(
            inMemory: true,
            recentMistakeReviewFetcher: { try $0.fetch(FetchDescriptor<PersistentReview>()) },
            retainedReviewActivityFetcher: { _ in throw ProgressHistoryContractError.readUnavailable }
        )
        let completedAt = Date(timeIntervalSince1970: 1_791_300_000)
        try seedAcceptedReview(in: persistence, completedAt: completedAt)

        await #expect(throws: ProgressHistoryContractError.readUnavailable) {
            try await makeRepository(persistence: persistence, defaults: defaults)
                .fetchProgress(now: completedAt.addingTimeInterval(1))
        }
        #expect(persistence.fetchDailyReviewCounts(from: completedAt, to: completedAt).values.reduce(0, +) == 1)
    }

    @Test("Malformed retained rows cannot become invented or silently dropped activity", arguments: [
        RetainedHistoryCorruption.missingDate, .negativeMeaningCount, .negativeReadingCount
    ])
    func malformedHistoryFailsCheckedRead(corruption: RetainedHistoryCorruption) async throws {
        let suiteName = "ProgressLocalActivityRepositoryTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let persistence = PersistenceManager(inMemory: true)
        let completedAt = Date(timeIntervalSince1970: 1_791_300_000)
        try seedAcceptedReview(in: persistence, completedAt: completedAt)
        let stored = try #require(persistence.context.fetch(FetchDescriptor<PersistentReview>()).first)
        switch corruption {
        case .missingDate: stored.createdAt = nil
        case .negativeMeaningCount: stored.incorrectMeaningAnswers = -1
        case .negativeReadingCount: stored.incorrectReadingAnswers = -1
        }
        try persistence.save()

        let expectedError: RetainedReviewActivityReadError = corruption == .missingDate
            ? .missingCompletionDate : .invalidAnswerCounts
        await #expect(throws: expectedError) {
            try await makeRepository(persistence: persistence, defaults: defaults)
                .fetchProgress(now: completedAt.addingTimeInterval(1))
        }
    }

    @Test("Account clearing removes retained activity without establishing complete history")
    func clearedHistoryRemainsExplicitlyPartial() async throws {
        let suiteName = "ProgressLocalActivityRepositoryTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let persistence = PersistenceManager(inMemory: true)
        let completedAt = Date(timeIntervalSince1970: 1_791_300_000)
        try seedAcceptedReview(in: persistence, completedAt: completedAt)
        let repository = makeRepository(persistence: persistence, defaults: defaults)
        let before = try await repository.fetchProgress(now: completedAt.addingTimeInterval(1))
        try #require(before.summary(for: .today).completed == 1)
        try persistence.clearAccountData()

        let after = try await repository.fetchProgress(now: completedAt.addingTimeInterval(1))

        #expect(after.activityByDay.isEmpty)
        #expect(after.summary(for: .today).completed == 0)
        #expect(after.summary(for: .today).correctPercentage == nil)
        #expect(after.activityCoverage == .retainedLocalHistory)
    }

    private func review(subjectID: Int, completedAt: Date) -> Review {
        Review(
            id: 0,
            object: "review",
            url: "https://api.wanikani.com/v2/reviews/0",
            dataUpdatedAt: completedAt,
            data: ReviewData(
                createdAt: completedAt,
                assignmentID: subjectID + 100,
                subjectID: subjectID,
                spacedRepetitionSystemID: 1,
                startingSRSStage: 1,
                endingSRSStage: 2,
                incorrectMeaningAnswers: 0,
                incorrectReadingAnswers: 0
            )
        )
    }

    private func makeRepository(
        persistence: PersistenceManager,
        defaults: UserDefaults
    ) -> ProgressRepository {
        ProgressRepository(
            api: WaniKaniAPI(
                networkClient: EmptyProgressHistoryTransport(),
                apiToken: "synthetic-local-contract-token"
            ),
            persistenceManager: persistence,
            preferencesManager: PreferencesManager(userDefaults: defaults)
        )
    }

    private func seedAcceptedReview(
        in persistence: PersistenceManager,
        completedAt: Date
    ) throws {
        try persistence.saveSubjectsOrThrow([
            SubjectData(
                id: 420,
                object: "radical",
                url: "https://api.wanikani.com/v2/subjects/420",
                dataUpdatedAt: nil,
                data: .radical(RadicalData(
                    createdAt: completedAt.addingTimeInterval(-86_400),
                    level: 1,
                    slug: "synthetic-radical",
                    documentURL: "https://www.wanikani.com/radicals/synthetic-radical",
                    characters: "一",
                    characterImages: [],
                    meanings: [Meaning(meaning: "One", primary: true, acceptedAnswer: true)],
                    auxiliaryMeanings: [],
                    amalgamationSubjectIDs: [],
                    meaningMnemonic: "Synthetic contract subject.",
                    lessonPosition: 0,
                    spacedRepetitionSystemID: 1
                ))
            )
        ])
        try persistence.saveSubmittedReview(Review(
            id: 0,
            object: "review",
            url: "https://api.wanikani.com/v2/reviews/0",
            dataUpdatedAt: completedAt,
            data: ReviewData(
                createdAt: completedAt,
                assignmentID: 42,
                subjectID: 420,
                spacedRepetitionSystemID: 1,
                startingSRSStage: 1,
                endingSRSStage: 1,
                incorrectMeaningAnswers: 1,
                incorrectReadingAnswers: 0
            )
        ))
    }

    private func pendingPayload(assignmentID: Int, completedAt: Date) -> ReviewMutationPayload {
        ReviewMutationPayload(
            assignmentID: assignmentID,
            subjectID: assignmentID * 10,
            subjectType: "radical",
            incorrectMeaningAnswers: 0,
            incorrectReadingAnswers: 0,
            createdAt: completedAt
        )
    }
}

/// Accepts only the two existing Progress reads. It has no URLSession, fallback,
/// mutable global state, or credential source. Allowing the deprecated empty
/// result lets the baseline fail on lost local activity rather than transport.
private struct EmptyProgressHistoryTransport: NetworkClient {
    func request<T: Decodable>(_ endpoint: Endpoint) async throws -> T {
        guard endpoint.method == .get,
              ["/reviews", "/review_statistics"].contains(endpoint.path) else {
            throw ProgressHistoryContractError.unexpectedRequest
        }
        let response = """
        {
          "object": "collection",
          "url": "https://api.wanikani.com/v2\(endpoint.path)",
          "pages": {"per_page": 500, "next_url": null, "previous_url": null},
          "total_count": 0,
          "data_updated_at": null,
          "data": []
        }
        """
        return try JSONDecoder().decode(T.self, from: Data(response.utf8))
    }
}

private actor StatisticsOnlyProgressTransport: NetworkClient {
    private(set) var paths: [String] = []

    func request<T: Decodable>(_ endpoint: Endpoint) async throws -> T {
        paths.append(endpoint.path)
        guard endpoint.method == .get, endpoint.path == "/review_statistics" else {
            throw ProgressHistoryContractError.unexpectedRequest
        }
        let response = """
        {
          "object": "collection",
          "url": "https://api.wanikani.com/v2/review_statistics",
          "pages": {"per_page": 500, "next_url": null, "previous_url": null},
          "total_count": 1,
          "data_updated_at": null,
          "data": [{
            "id": 42, "object": "review_statistic", "url": "synthetic-statistic",
            "data_updated_at": null,
            "data": {
              "created_at": 0, "subject_id": 420, "subject_type": "radical",
              "meaning_correct": 1, "meaning_incorrect": 1,
              "meaning_max_streak": 1, "meaning_current_streak": 1,
              "reading_correct": 0, "reading_incorrect": 0,
              "reading_max_streak": 0, "reading_current_streak": 0,
              "percentage_correct": 50, "hidden": false
            }
          }]
        }
        """
        return try JSONDecoder().decode(T.self, from: Data(response.utf8))
    }
}

enum RetainedHistoryCorruption {
    case missingDate
    case negativeMeaningCount
    case negativeReadingCount
}

private enum ProgressHistoryContractError: Error, Equatable {
    case unexpectedRequest
    case readUnavailable
}
