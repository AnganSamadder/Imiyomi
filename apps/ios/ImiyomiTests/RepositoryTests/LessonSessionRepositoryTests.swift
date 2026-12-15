import XCTest
@testable import WaniKaniCore

@MainActor
final class LessonSessionRepositoryTests: XCTestCase {
    private var persistenceManager: PersistenceManager!
    private var subjectRepository: MockSubjectRepository!
    private var networkClient: MockNetworkClient!
    private var sut: LessonSessionRepository!
    private var preferences: PreferencesManager!
    private var defaultsSuiteName: String!
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        persistenceManager = PersistenceManager(inMemory: true)
        subjectRepository = MockSubjectRepository()
        networkClient = MockNetworkClient()
        defaultsSuiteName = "LessonSessionRepositoryTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: defaultsSuiteName)!
        defaults.removePersistentDomain(forName: defaultsSuiteName)
        preferences = PreferencesManager(userDefaults: defaults)
        sut = LessonSessionRepository(
            persistenceManager: persistenceManager,
            subjectRepository: subjectRepository,
            api: WaniKaniAPI(networkClient: networkClient, apiToken: "fixture-token"),
            preferencesManager: preferences
        )
    }

    override func tearDown() {
        sut = nil
        networkClient = nil
        subjectRepository = nil
        persistenceManager = nil
        UserDefaults(suiteName: defaultsSuiteName)?.removePersistentDomain(forName: defaultsSuiteName)
        preferences = nil
        defaults = nil
        defaultsSuiteName = nil
        super.tearDown()
    }

    func test_fetchLessonQueue_pairsSubjectWithAssignmentIdentity() async throws {
        persistenceManager.saveAssignments([
            makeAssignment(id: 42, subjectID: 100, startedAt: nil, srsStage: 0)
        ])
        subjectRepository.mockSubjects = [
            SubjectSnapshot(
                id: 100,
                object: "kanji",
                characters: "部",
                slug: "part",
                level: 1,
                meanings: [MeaningSnapshot(meaning: "Part", primary: true, acceptedAnswer: true)],
                readings: [ReadingSnapshot(reading: "ぶ", primary: true, acceptedAnswer: true)]
            )
        ]

        let queue = try await sut.fetchLessonQueue()

        XCTAssertEqual(queue.count, 1)
        XCTAssertEqual(queue.first?.assignmentID, 42)
        XCTAssertEqual(queue.first?.subject.id, 100)
    }

    func test_completeLesson_startsAssignmentAndPersistsServerState() async throws {
        let startedAt = Date(timeIntervalSince1970: 1_723_000_000)
        persistenceManager.saveAssignments([
            makeAssignment(id: 42, subjectID: 100, startedAt: nil, srsStage: 0)
        ])
        networkClient.responses = [
            ResourceEnvelope(
                object: "assignment",
                url: "https://api.wanikani.com/v2/assignments/42",
                dataUpdatedAt: nil,
                data: AssignmentData(
                    createdAt: Date(timeIntervalSince1970: 1_700_000_000),
                    subjectID: 100,
                    subjectType: .kanji,
                    srsStage: 1,
                    unlockedAt: Date(timeIntervalSince1970: 1_710_000_000),
                    startedAt: startedAt,
                    availableAt: Date(timeIntervalSince1970: 1_723_014_400)
                )
            )
        ]

        try await sut.completeLesson(assignmentID: 42, startedAt: startedAt)

        XCTAssertEqual(networkClient.capturedEndpoints.count, 1)
        XCTAssertEqual(networkClient.capturedEndpoints.first?.path, "/assignments/42/start")
        XCTAssertEqual(networkClient.capturedEndpoints.first?.method, .put)
        let requestBody = try XCTUnwrap(networkClient.capturedEndpoints.first?.body)
        let requestJSON = try XCTUnwrap(
            JSONSerialization.jsonObject(with: requestBody) as? [String: Any]
        )
        let assignmentJSON = try XCTUnwrap(requestJSON["assignment"] as? [String: Any])
        XCTAssertEqual(assignmentJSON["started_at"] as? String, "2024-08-07T03:06:40Z")
        XCTAssertEqual(persistenceManager.fetchAssignmentSnapshot(id: 42)?.srsStage, 1)
        XCTAssertEqual(persistenceManager.fetchAssignmentSnapshot(id: 42)?.startedAt, startedAt)
    }

    func test_completeLesson_whenSuccessfulResponseDoesNotConfirmStart_failsClosed() async {
        networkClient.responses = [
            ResourceEnvelope(
                object: "assignment",
                url: "https://api.wanikani.com/v2/assignments/42",
                dataUpdatedAt: nil,
                data: makeAssignment(id: 42, subjectID: 100, startedAt: nil, srsStage: 0).data
            )
        ]

        do {
            try await sut.completeLesson(
                assignmentID: 42,
                startedAt: Date(timeIntervalSince1970: 1_723_000_000)
            )
            XCTFail("A 2xx response without started_at must remain ambiguous.")
        } catch {
            XCTAssertEqual(
                error as? LessonCompletionReconciliationError,
                .unconfirmedStartResponse
            )
        }

        XCTAssertNil(persistenceManager.fetchAssignmentSnapshot(id: 42)?.startedAt)
    }

    func test_reconcileLessonCompletion_whenAssignmentIsStarted_returnsStartedAndPersistsServerState() async throws {
        let startedAt = Date(timeIntervalSince1970: 1_723_000_000)
        networkClient.responses = [
            ResourceEnvelope(
                object: "assignment",
                url: "https://api.wanikani.com/v2/assignments/42",
                dataUpdatedAt: nil,
                data: makeAssignment(id: 42, subjectID: 100, startedAt: startedAt, srsStage: 1).data
            )
        ]

        let result = try await sut.reconcileLessonCompletion(assignmentID: 42)

        XCTAssertEqual(result, .confirmedStarted)
        XCTAssertEqual(networkClient.capturedEndpoints.first?.path, "/assignments/42")
        XCTAssertEqual(networkClient.capturedEndpoints.first?.method, .get)
        XCTAssertEqual(persistenceManager.fetchAssignmentSnapshot(id: 42)?.startedAt, startedAt)
    }

    func test_reconcileLessonCompletion_whenAssignmentIsNotStarted_returnsNotStarted() async throws {
        networkClient.responses = [
            ResourceEnvelope(
                object: "assignment",
                url: "https://api.wanikani.com/v2/assignments/42",
                dataUpdatedAt: nil,
                data: makeAssignment(id: 42, subjectID: 100, startedAt: nil, srsStage: 0).data
            )
        ]

        let result = try await sut.reconcileLessonCompletion(assignmentID: 42)

        XCTAssertEqual(result, .confirmedNotStarted)
        XCTAssertEqual(networkClient.capturedEndpoints.first?.path, "/assignments/42")
        XCTAssertEqual(networkClient.capturedEndpoints.first?.method, .get)
    }

    func test_reconcileLessonCompletion_whileStartIsInFlight_waitsForStartBeforeAuthorizingRetry() async throws {
        let startedAt = Date(timeIntervalSince1970: 1_723_000_000)
        let controlledNetworkClient = ControlledLessonStartNetworkClient(
            startResponse: ResourceEnvelope(
                object: "assignment",
                url: "https://api.wanikani.com/v2/assignments/42",
                dataUpdatedAt: nil,
                data: makeAssignment(
                    id: 42,
                    subjectID: 100,
                    startedAt: startedAt,
                    srsStage: 1
                ).data
            ),
            statusResponse: ResourceEnvelope(
                object: "assignment",
                url: "https://api.wanikani.com/v2/assignments/42",
                dataUpdatedAt: nil,
                data: makeAssignment(
                    id: 42,
                    subjectID: 100,
                    startedAt: nil,
                    srsStage: 0
                ).data
            )
        )
        let repository = LessonSessionRepository(
            persistenceManager: persistenceManager,
            subjectRepository: subjectRepository,
            api: WaniKaniAPI(networkClient: controlledNetworkClient, apiToken: "fixture-token"),
            preferencesManager: preferences
        )

        let startTask = Task {
            try await repository.completeLesson(
                assignmentID: 42,
                startedAt: Date(timeIntervalSince1970: 1_723_000_000)
            )
        }
        await controlledNetworkClient.waitForStartRequest()
        let reconciliationTask = Task {
            try await repository.reconcileLessonCompletion(assignmentID: 42)
        }
        await Task.yield()

        let pathsBeforeStartResponse = await controlledNetworkClient.capturedPaths()
        XCTAssertEqual(pathsBeforeStartResponse, ["/assignments/42/start"])

        await controlledNetworkClient.finishStartRequest()
        try await startTask.value
        let reconciliation = try await reconciliationTask.value

        XCTAssertEqual(reconciliation, .confirmedStarted)
        let pathsAfterReconciliation = await controlledNetworkClient.capturedPaths()
        XCTAssertEqual(pathsAfterReconciliation, ["/assignments/42/start"])
    }

    func test_reconcileLessonCompletion_acrossRepositoryInstances_waitsForSharedStart() async throws {
        let startedAt = Date(timeIntervalSince1970: 1_723_000_000)
        let controlledNetworkClient = ControlledLessonStartNetworkClient(
            startResponse: ResourceEnvelope(
                object: "assignment",
                url: "https://api.wanikani.com/v2/assignments/42",
                dataUpdatedAt: nil,
                data: makeAssignment(
                    id: 42,
                    subjectID: 100,
                    startedAt: startedAt,
                    srsStage: 1
                ).data
            ),
            statusResponse: ResourceEnvelope(
                object: "assignment",
                url: "https://api.wanikani.com/v2/assignments/42",
                dataUpdatedAt: nil,
                data: makeAssignment(id: 42, subjectID: 100, startedAt: nil, srsStage: 0).data
            )
        )
        let coordinator = LessonAssignmentStartCoordinator()
        let api = WaniKaniAPI(networkClient: controlledNetworkClient, apiToken: "fixture-token")
        let firstRepository = LessonSessionRepository(
            persistenceManager: persistenceManager,
            subjectRepository: subjectRepository,
            api: api,
            preferencesManager: preferences,
            assignmentStartCoordinator: coordinator
        )
        let reopenedRepository = LessonSessionRepository(
            persistenceManager: persistenceManager,
            subjectRepository: subjectRepository,
            api: api,
            preferencesManager: preferences,
            assignmentStartCoordinator: coordinator
        )

        let startTask = Task {
            try await firstRepository.completeLesson(
                assignmentID: 42,
                startedAt: Date(timeIntervalSince1970: 1_723_000_000)
            )
        }
        await controlledNetworkClient.waitForStartRequest()
        let reconciliationTask = Task {
            try await reopenedRepository.reconcileLessonCompletion(assignmentID: 42)
        }
        await Task.yield()

        let pathsBeforeStartResponse = await controlledNetworkClient.capturedPaths()
        XCTAssertEqual(pathsBeforeStartResponse, ["/assignments/42/start"])

        await controlledNetworkClient.finishStartRequest()
        try await startTask.value
        let reconciliation = try await reconciliationTask.value

        XCTAssertEqual(reconciliation, .confirmedStarted)
        let finalPaths = await controlledNetworkClient.capturedPaths()
        XCTAssertEqual(finalPaths, ["/assignments/42/start"])
    }

    func test_completeLesson_whenAccountScopeIsInvalidated_doesNotPersistLateResponse() async {
        let startedAt = Date(timeIntervalSince1970: 1_723_000_000)
        let controlledNetworkClient = ControlledLessonStartNetworkClient(
            startResponse: ResourceEnvelope(
                object: "assignment",
                url: "https://api.wanikani.com/v2/assignments/42",
                dataUpdatedAt: nil,
                data: makeAssignment(
                    id: 42,
                    subjectID: 100,
                    startedAt: startedAt,
                    srsStage: 1
                ).data
            ),
            statusResponse: ResourceEnvelope(
                object: "assignment",
                url: "https://api.wanikani.com/v2/assignments/42",
                dataUpdatedAt: nil,
                data: makeAssignment(id: 42, subjectID: 100, startedAt: nil, srsStage: 0).data
            )
        )
        let coordinator = LessonAssignmentStartCoordinator()
        let repository = LessonSessionRepository(
            persistenceManager: persistenceManager,
            subjectRepository: subjectRepository,
            api: WaniKaniAPI(
                networkClient: controlledNetworkClient,
                apiToken: "old-account-fixture-token"
            ),
            preferencesManager: preferences,
            assignmentStartCoordinator: coordinator,
            assignmentStartAccountScope: "old-account"
        )

        let completionTask = Task {
            try await repository.completeLesson(
                assignmentID: 42,
                startedAt: Date(timeIntervalSince1970: 1_723_000_000)
            )
        }
        await controlledNetworkClient.waitForStartRequest()

        coordinator.invalidateAllAccountScopes()
        await controlledNetworkClient.finishStartRequest()

        do {
            try await completionTask.value
            XCTFail("An old-account response must not persist after account invalidation.")
        } catch {
            XCTAssertEqual(
                error as? LessonCompletionReconciliationError,
                .accountChanged
            )
        }
        XCTAssertNil(persistenceManager.fetchAssignmentSnapshot(id: 42))
    }

    func test_reconcileLessonCompletion_whenAccountInvalidatesDuringSharedStart_doesNotIssueStatusRequest() async {
        let startedAt = Date(timeIntervalSince1970: 1_723_000_000)
        let controlledNetworkClient = ControlledLessonStartNetworkClient(
            startResponse: ResourceEnvelope(
                object: "assignment",
                url: "https://api.wanikani.com/v2/assignments/42",
                dataUpdatedAt: nil,
                data: makeAssignment(
                    id: 42,
                    subjectID: 100,
                    startedAt: startedAt,
                    srsStage: 1
                ).data
            ),
            statusResponse: ResourceEnvelope(
                object: "assignment",
                url: "https://api.wanikani.com/v2/assignments/42",
                dataUpdatedAt: nil,
                data: makeAssignment(id: 42, subjectID: 100, startedAt: nil, srsStage: 0).data
            ),
            failsStartAfterRelease: true
        )
        let coordinator = LessonAssignmentStartCoordinator()
        let repository = LessonSessionRepository(
            persistenceManager: persistenceManager,
            subjectRepository: subjectRepository,
            api: WaniKaniAPI(
                networkClient: controlledNetworkClient,
                apiToken: "old-account-fixture-token"
            ),
            preferencesManager: preferences,
            assignmentStartCoordinator: coordinator,
            assignmentStartAccountScope: "old-account"
        )

        let completionTask = Task {
            try await repository.completeLesson(
                assignmentID: 42,
                startedAt: Date(timeIntervalSince1970: 1_723_000_000)
            )
        }
        await controlledNetworkClient.waitForStartRequest()
        let reconciliationTask = Task {
            try await repository.reconcileLessonCompletion(assignmentID: 42)
        }
        await Task.yield()

        coordinator.invalidateAllAccountScopes()
        await controlledNetworkClient.finishStartRequest()

        _ = try? await completionTask.value
        do {
            _ = try await reconciliationTask.value
            XCTFail("Reconciliation must fail closed after account invalidation.")
        } catch {
            XCTAssertEqual(error as? LessonCompletionReconciliationError, .accountChanged)
        }
        let capturedPaths = await controlledNetworkClient.capturedPaths()
        XCTAssertEqual(capturedPaths, ["/assignments/42/start"])
    }

    func test_reconcileLessonCompletion_whenAssignmentPersistenceFails_doesNotReportStarted() async {
        let startedAt = Date(timeIntervalSince1970: 1_723_000_000)
        networkClient.responses = [
            ResourceEnvelope(
                object: "assignment",
                url: "https://api.wanikani.com/v2/assignments/42",
                dataUpdatedAt: nil,
                data: makeAssignment(
                    id: 42,
                    subjectID: 100,
                    startedAt: startedAt,
                    srsStage: 1
                ).data
            )
        ]
        let persistenceError = NSError(
            domain: "LessonSessionRepositoryTests",
            code: 77,
            userInfo: [NSLocalizedDescriptionKey: "Assignment storage unavailable."]
        )
        let repository = LessonSessionRepository(
            persistenceManager: persistenceManager,
            subjectRepository: subjectRepository,
            api: WaniKaniAPI(networkClient: networkClient, apiToken: "fixture-token"),
            preferencesManager: preferences,
            persistAssignment: { _ in throw persistenceError }
        )

        do {
            _ = try await repository.reconcileLessonCompletion(assignmentID: 42)
            XCTFail("Expected Assignment persistence to fail.")
        } catch {
            XCTAssertEqual(error.localizedDescription, "Assignment storage unavailable.")
        }

        XCTAssertNil(persistenceManager.fetchAssignmentSnapshot(id: 42))
    }

    func test_fetchLessonQueue_limitsNewSessionToConfiguredBatchSize() async throws {
        preferences.lessonsBatchSize = 3
        persistenceManager.saveAssignments((1...5).map {
            makeAssignment(id: $0, subjectID: 100 + $0, startedAt: nil, srsStage: 0)
        })
        subjectRepository.mockSubjects = (1...5).map {
            SubjectSnapshot(
                id: 100 + $0,
                object: "radical",
                characters: "\($0)",
                slug: "subject-\($0)",
                level: 1,
                meanings: [MeaningSnapshot(meaning: "Subject \($0)", primary: true, acceptedAnswer: true)],
                readings: []
            )
        }

        let queue = try await sut.fetchLessonQueue()

        XCTAssertEqual(queue.count, 3)
    }

    func test_fetchAvailableLessonQueue_ignoresConfiguredBatchLimit() async throws {
        preferences.lessonsBatchSize = 3
        persistenceManager.saveAssignments((1...5).map {
            makeAssignment(id: $0, subjectID: 100 + $0, startedAt: nil, srsStage: 0)
        })
        subjectRepository.mockSubjects = (1...5).map {
            SubjectSnapshot(
                id: 100 + $0,
                object: $0.isMultiple(of: 2) ? "kanji" : "radical",
                characters: "\($0)",
                slug: "subject-\($0)",
                level: $0 < 4 ? 1 : 2,
                meanings: [MeaningSnapshot(meaning: "Subject \($0)", primary: true, acceptedAnswer: true)],
                readings: []
            )
        }

        let queue = try await sut.fetchAvailableLessonQueue()

        XCTAssertEqual(queue.count, 5)
        XCTAssertEqual(Set(queue.map(\.assignmentID)), Set(1...5))
    }

    func test_fetchAvailableLessonQueue_whenSlugConflictsWithLessonPosition_usesLessonPosition() async throws {
        persistenceManager.saveAssignments([
            makeAssignment(id: 1, subjectID: 101, startedAt: nil, srsStage: 0),
            makeAssignment(id: 2, subjectID: 102, startedAt: nil, srsStage: 0)
        ])
        subjectRepository.mockSubjects = [
            SubjectSnapshot(
                id: 101,
                object: "radical",
                characters: "A",
                slug: "alpha",
                level: 1,
                lessonPosition: 2,
                meanings: [MeaningSnapshot(meaning: "Alpha", primary: true, acceptedAnswer: true)],
                readings: []
            ),
            SubjectSnapshot(
                id: 102,
                object: "radical",
                characters: "Z",
                slug: "zeta",
                level: 1,
                lessonPosition: 1,
                meanings: [MeaningSnapshot(meaning: "Zeta", primary: true, acceptedAnswer: true)],
                readings: []
            )
        ]

        let queue = try await sut.fetchAvailableLessonQueue()

        XCTAssertEqual(queue.map(\.assignmentID), [2, 1])
        XCTAssertEqual(queue.map(\.subject.lessonPosition), [1, 2])
    }

    func test_fetchAvailableLessonQueue_whenLessonPositionsAreMixed_ordersPositionedBeforeNil() async throws {
        persistenceManager.saveAssignments([
            makeAssignment(id: 1, subjectID: 101, startedAt: nil, srsStage: 0),
            makeAssignment(id: 2, subjectID: 103, startedAt: nil, srsStage: 0),
            makeAssignment(id: 3, subjectID: 102, startedAt: nil, srsStage: 0)
        ])
        subjectRepository.mockSubjects = [
            SubjectSnapshot(
                id: 101,
                object: "radical",
                characters: "Z",
                slug: "zeta",
                level: 1,
                lessonPosition: 1,
                meanings: [MeaningSnapshot(meaning: "Zeta", primary: true, acceptedAnswer: true)],
                readings: []
            ),
            SubjectSnapshot(
                id: 102,
                object: "radical",
                characters: "A",
                slug: "alpha",
                level: 1,
                lessonPosition: 2,
                meanings: [MeaningSnapshot(meaning: "Alpha", primary: true, acceptedAnswer: true)],
                readings: []
            ),
            SubjectSnapshot(
                id: 103,
                object: "radical",
                characters: "B",
                slug: "beta",
                level: 1,
                lessonPosition: nil,
                meanings: [MeaningSnapshot(meaning: "Beta", primary: true, acceptedAnswer: true)],
                readings: []
            )
        ]

        let queue = try await sut.fetchAvailableLessonQueue()

        XCTAssertEqual(queue.map(\.assignmentID), [1, 3, 2])
        XCTAssertEqual(queue.map(\.subject.lessonPosition), [1, 2, nil])
    }

    func test_fetchDailyLessonAllowance_countsAcceptedStartsInLocalDayAndResetsAtMidnight() async throws {
        var localCalendar = Calendar(identifier: .gregorian)
        localCalendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: -8 * 3_600))
        let midnight = try XCTUnwrap(localCalendar.date(from: DateComponents(
            year: 2026, month: 9, day: 9
        )))
        var currentDate = midnight.addingTimeInterval(60)
        preferences.maximumDailyLessons = 2
        persistenceManager.saveAssignments([
            makeAssignment(id: 1, subjectID: 101, startedAt: midnight.addingTimeInterval(-60), srsStage: 1),
            makeAssignment(id: 2, subjectID: 102, startedAt: midnight, srsStage: 1),
            makeAssignment(id: 3, subjectID: 103, startedAt: nil, srsStage: 0)
        ])
        let repository = LessonSessionRepository(
            persistenceManager: persistenceManager,
            subjectRepository: subjectRepository,
            api: WaniKaniAPI(networkClient: networkClient, apiToken: "fixture-token"),
            preferencesManager: preferences,
            now: { currentDate },
            calendar: { localCalendar }
        )

        let remainingToday = try await repository.fetchDailyLessonAllowance()
        XCTAssertEqual(remainingToday, 1)
        currentDate = try XCTUnwrap(localCalendar.date(byAdding: .day, value: 1, to: currentDate))
        let remainingTomorrow = try await repository.fetchDailyLessonAllowance()
        XCTAssertEqual(remainingTomorrow, 2)
        preferences.maximumDailyLessons = 0
        let zeroAllowance = try await repository.fetchDailyLessonAllowance()
        XCTAssertEqual(zeroAllowance, 0)
        XCTAssertTrue(networkClient.capturedEndpoints.isEmpty)
    }

    func test_fetchLessonQueue_whenDailyAllowanceIsZero_restoresAdvancedSelectionBeforeApplyingCap() async throws {
        seedAvailableLessons(count: 3)
        preferences.maximumDailyLessons = 0
        let emptyRecommendation = try await sut.fetchLessonQueue()
        let advanced = try await sut.fetchAvailableLessonQueue()
        XCTAssertTrue(emptyRecommendation.isEmpty)
        XCTAssertEqual(advanced.map(\.assignmentID), [1, 2, 3])
        try preferences.saveLessonSession(LessonSessionSnapshot(
            remainingAssignmentIDs: [3, 1],
            totalAssignmentCount: 2,
            phase: .studying,
            questionType: .meaning,
            currentStudyAssignmentID: 3
        ))
        let reconstructed = LessonSessionRepository(
            persistenceManager: persistenceManager,
            subjectRepository: subjectRepository,
            api: WaniKaniAPI(networkClient: networkClient, apiToken: "fixture-token"),
            preferencesManager: preferences
        )

        let restored = try await reconstructed.fetchLessonQueue()
        XCTAssertEqual(restored.map(\.assignmentID), [3, 1])
        XCTAssertEqual(try preferences.loadLessonSession()?.currentStudyAssignmentID, 3)
        let allowance = try await reconstructed.fetchDailyLessonAllowance()
        XCTAssertEqual(allowance, 0)
        XCTAssertTrue(networkClient.capturedEndpoints.isEmpty)
    }

    func test_fetchLessonQueue_capsTodaysRecommendationsButAdvancedQueueRemainsAvailable() async throws {
        preferences.lessonsBatchSize = 10
        preferences.maximumDailyLessons = 3
        let now = Date()
        persistenceManager.saveAssignments([
            makeAssignment(id: 1, subjectID: 101, startedAt: now, srsStage: 1),
            makeAssignment(id: 2, subjectID: 102, startedAt: now, srsStage: 1)
        ] + (3...7).map {
            makeAssignment(id: $0, subjectID: 100 + $0, startedAt: nil, srsStage: 0)
        })
        subjectRepository.mockSubjects = (3...7).map {
            SubjectSnapshot(
                id: 100 + $0,
                object: "radical",
                characters: "\($0)",
                slug: "subject-\($0)",
                level: 1,
                meanings: [MeaningSnapshot(meaning: "Subject \($0)", primary: true, acceptedAnswer: true)],
                readings: []
            )
        }

        let today = try await sut.fetchLessonQueue()
        let advanced = try await sut.fetchAvailableLessonQueue()

        XCTAssertEqual(today.count, 1)
        XCTAssertEqual(advanced.count, 5)

        preferences.maximumDailyLessons = 0
        let zeroCapQueue = try await sut.fetchLessonQueue()
        let zeroCapAdvancedQueue = try await sut.fetchAvailableLessonQueue()
        XCTAssertTrue(zeroCapQueue.isEmpty)
        XCTAssertEqual(zeroCapAdvancedQueue.count, 5)
    }

    func test_fetchLessonQueue_whenLegacyMirrorIsStale_usesAuthoritativeSnapshot() async throws {
        try preferences.saveStudySettingsSnapshot(makeStudySettings(batchSize: 5, dailyLimit: 8))
        preferences.lessonsBatchSize = 3
        preferences.maximumDailyLessons = 1
        seedAvailableLessons(count: 6)

        let queue = try await sut.fetchLessonQueue()
        let settings = await sut.fetchStudySettings()

        XCTAssertEqual(queue.count, 5)
        XCTAssertEqual(settings.lessonBatchSize, 5)
        XCTAssertEqual(settings.maximumDailyLessons, 8)
    }

    func test_fetchLessonQueue_whenAuthoritativeSnapshotIsCorrupt_usesSafeDefaults() async throws {
        let defaults = UserDefaults(suiteName: defaultsSuiteName)!
        defaults.set(Data("corrupt".utf8), forKey: "studySettingsSnapshot.v1")
        preferences.lessonsBatchSize = 10
        preferences.maximumDailyLessons = 100
        seedAvailableLessons(count: 8)

        let queue = try await sut.fetchLessonQueue()
        let settings = await sut.fetchStudySettings()

        XCTAssertEqual(queue.count, 5)
        XCTAssertEqual(settings.lessonBatchSize, 5)
        XCTAssertEqual(settings.maximumDailyLessons, 15)
    }

    func test_fetchRelatedSubjects_returnsRequestedRelationshipSnapshots() async throws {
        subjectRepository.mockSubjects = [
            SubjectSnapshot(
                id: 201,
                object: "radical",
                characters: "木",
                slug: "tree",
                level: 1,
                meanings: [MeaningSnapshot(meaning: "Tree", primary: true, acceptedAnswer: true)],
                readings: []
            ),
            SubjectSnapshot(
                id: 301,
                object: "vocabulary",
                characters: "学校",
                slug: "school",
                level: 1,
                meanings: [MeaningSnapshot(meaning: "School", primary: true, acceptedAnswer: true)],
                readings: []
            )
        ]

        let related = try await sut.fetchRelatedSubjects(ids: [301])

        XCTAssertEqual(related.map(\.id), [301])
    }

    func test_lessonSession_roundTripsAcrossRepositoryInstances() async {
        let snapshot = LessonSessionSnapshot(
            remainingAssignmentIDs: [42, 43],
            phase: .quizzing,
            questionType: .reading,
            draftAnswer: "こう",
            pendingCompletionAssignmentID: 42,
            submissionErrorMessage: "The Internet connection appears to be offline."
        )
        await sut.saveLessonSession(snapshot)
        let restoredRepository = LessonSessionRepository(
            persistenceManager: persistenceManager,
            subjectRepository: subjectRepository,
            api: WaniKaniAPI(networkClient: networkClient, apiToken: "fixture-token"),
            preferencesManager: preferences
        )

        let restored = await restoredRepository.fetchLessonSession()
        XCTAssertEqual(restored, snapshot)
    }

    func test_lessonSession_whenIncorrectFeedbackIsPending_roundTripsGradedPayload() async {
        let snapshot = LessonSessionSnapshot(
            remainingAssignmentIDs: [42],
            phase: .quizzing,
            questionType: .reading,
            quizPrompts: [
                LessonQuizPromptSnapshot(assignmentID: 42, questionType: .reading)
            ],
            gradedIncorrectAnswer: LessonGradedIncorrectAnswerSnapshot(
                assignmentID: 42,
                questionType: .reading,
                submittedAnswer: "がく",
                expectedAnswer: "こう"
            )
        )
        await sut.saveLessonSession(snapshot)
        let restoredRepository = LessonSessionRepository(
            persistenceManager: persistenceManager,
            subjectRepository: subjectRepository,
            api: WaniKaniAPI(networkClient: networkClient, apiToken: "fixture-token"),
            preferencesManager: preferences
        )

        let restored = await restoredRepository.fetchLessonSession()

        XCTAssertEqual(restored, snapshot)
    }

    func test_lessonSession_afterAccountInvalidation_oldRepositoryCannotReadRewriteOrClearReplacementSession() async {
        let coordinator = LessonAssignmentStartCoordinator()
        let oldRepository = LessonSessionRepository(
            persistenceManager: persistenceManager,
            subjectRepository: subjectRepository,
            api: WaniKaniAPI(networkClient: networkClient, apiToken: "old-account-fixture-token"),
            preferencesManager: preferences,
            assignmentStartCoordinator: coordinator,
            assignmentStartAccountScope: "old-account"
        )
        let oldSession = LessonSessionSnapshot(
            remainingAssignmentIDs: [42],
            phase: .quizzing,
            questionType: .meaning,
            pendingCompletionAssignmentID: 42,
            completionIntentState: .unknown
        )
        await oldRepository.saveLessonSession(oldSession)
        XCTAssertEqual(preferences.lessonSession, oldSession)

        coordinator.invalidateAllAccountScopes()
        preferences.lessonSession = nil

        await oldRepository.saveLessonSession(oldSession)
        XCTAssertNil(preferences.lessonSession)
        let staleReadAfterClear = await oldRepository.fetchLessonSession()
        XCTAssertNil(staleReadAfterClear)

        let replacementSession = LessonSessionSnapshot(
            remainingAssignmentIDs: [84],
            phase: .studying,
            questionType: .reading
        )
        preferences.lessonSession = replacementSession

        await oldRepository.clearLessonSession()
        XCTAssertEqual(preferences.lessonSession, replacementSession)
        let staleReadAfterReplacement = await oldRepository.fetchLessonSession()
        XCTAssertNil(staleReadAfterReplacement)
    }

    func test_fetchLessonQueue_whenAccountInvalidatesDuringSubjectFetch_preservesReplacementSession() async {
        persistenceManager.saveAssignments([
            makeAssignment(id: 42, subjectID: 100, startedAt: nil, srsStage: 0)
        ])
        let controlledSubjectRepository = ControlledLessonSubjectRepository(
            subjects: [
                SubjectSnapshot(
                    id: 100,
                    object: "radical",
                    characters: "一",
                    slug: "ground",
                    level: 1,
                    meanings: [
                        MeaningSnapshot(
                            meaning: "Ground",
                            primary: true,
                            acceptedAnswer: true
                        )
                    ],
                    readings: []
                )
            ]
        )
        let coordinator = LessonAssignmentStartCoordinator()
        let oldRepository = LessonSessionRepository(
            persistenceManager: persistenceManager,
            subjectRepository: controlledSubjectRepository,
            api: WaniKaniAPI(networkClient: networkClient, apiToken: "old-account-fixture-token"),
            preferencesManager: preferences,
            assignmentStartCoordinator: coordinator,
            assignmentStartAccountScope: "old-account"
        )

        let fetchTask = Task {
            try await oldRepository.fetchLessonQueue()
        }
        await controlledSubjectRepository.waitForFetch()

        coordinator.invalidateAllAccountScopes()
        let replacementSession = LessonSessionSnapshot(
            remainingAssignmentIDs: [84],
            phase: .studying,
            questionType: .reading
        )
        preferences.lessonSession = replacementSession
        await controlledSubjectRepository.finishFetch()

        do {
            _ = try await fetchTask.value
            XCTFail("A queue fetch suspended across account invalidation must fail closed.")
        } catch {
            XCTAssertEqual(
                error as? LessonCompletionReconciliationError,
                .accountChanged
            )
        }
        XCTAssertEqual(preferences.lessonSession, replacementSession)
    }

    func test_loadPersistedLessonSession_whenBytesAreCorrupt_quarantinesAndFailsClosedUntilReset() async throws {
        let corruptData = Data("not-a-lesson-session".utf8)
        defaults.set(corruptData, forKey: "lessonSession")

        do {
            _ = try await sut.loadPersistedLessonSession()
            XCTFail("Expected corrupt Lesson progress to fail closed")
        } catch let error as LessonSessionPersistenceError {
            XCTAssertEqual(error, .corruptedSessionQuarantined)
        }

        XCTAssertNil(defaults.data(forKey: "lessonSession"))
        XCTAssertEqual(defaults.data(forKey: "lessonSession.quarantine.v1"), corruptData)
        XCTAssertTrue(defaults.bool(forKey: "lessonSession.corrupted.v1"))

        do {
            try await sut.persistLessonSession(
                LessonSessionSnapshot(
                    remainingAssignmentIDs: [42],
                    phase: .studying,
                    questionType: .meaning
                )
            )
            XCTFail("Expected replacement to remain blocked while quarantine exists")
        } catch let error as LessonSessionPersistenceError {
            XCTAssertEqual(error, .corruptedSessionQuarantined)
        }

        do {
            try await sut.discardPersistedLessonSession()
            XCTFail("Expected ordinary clear to preserve the quarantine boundary")
        } catch let error as LessonSessionPersistenceError {
            XCTAssertEqual(error, .corruptedSessionQuarantined)
        }

        try await sut.resetLessonSessionPersistence()
        XCTAssertNil(defaults.data(forKey: "lessonSession.quarantine.v1"))
        XCTAssertFalse(defaults.bool(forKey: "lessonSession.corrupted.v1"))

        let replacement = LessonSessionSnapshot(
            remainingAssignmentIDs: [42],
            phase: .studying,
            questionType: .meaning
        )
        try await sut.persistLessonSession(replacement)
        let restored = try await sut.loadPersistedLessonSession()
        XCTAssertEqual(restored, replacement)
    }

    func test_legacyLessonSessionMethods_whenPersistenceIsQuarantined_cannotOverwriteOrClearEvidence() async {
        let corruptData = Data("legacy-corrupt-session".utf8)
        defaults.set(corruptData, forKey: "lessonSession")

        let legacyFetch = await sut.fetchLessonSession()
        let quarantine = defaults.data(forKey: "lessonSession.quarantine.v1")
        await sut.saveLessonSession(
            LessonSessionSnapshot(
                remainingAssignmentIDs: [42],
                phase: .studying,
                questionType: .meaning
            )
        )
        await sut.clearLessonSession()

        XCTAssertNil(legacyFetch)
        XCTAssertEqual(quarantine, corruptData)
        XCTAssertEqual(defaults.data(forKey: "lessonSession.quarantine.v1"), corruptData)
        XCTAssertTrue(defaults.bool(forKey: "lessonSession.corrupted.v1"))
        do {
            _ = try await sut.loadPersistedLessonSession()
            XCTFail("Expected legacy calls to preserve the quarantine boundary")
        } catch let error as LessonSessionPersistenceError {
            XCTAssertEqual(error, .corruptedSessionQuarantined)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func test_fetchLessonQueue_whenSessionBytesAreCorrupt_surfacesQuarantineInsteadOfStartingReplacementQueue() async {
        seedAvailableLessons(count: 1)
        defaults.set(Data("corrupt-queue-session".utf8), forKey: "lessonSession")

        do {
            _ = try await sut.fetchLessonQueue()
            XCTFail("Expected queue construction to stop at the quarantine boundary")
        } catch let error as LessonSessionPersistenceError {
            XCTAssertEqual(error, .corruptedSessionQuarantined)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }

        XCTAssertTrue(defaults.bool(forKey: "lessonSession.corrupted.v1"))
        XCTAssertEqual(
            defaults.data(forKey: "lessonSession.quarantine.v1"),
            Data("corrupt-queue-session".utf8)
        )
    }

    func test_sessionManager_clearSession_removesActiveQuarantineMarkerAndRawEvidence() throws {
        defaults.set(Data("active".utf8), forKey: "lessonSession")
        defaults.set(Data("quarantine".utf8), forKey: "lessonSession.quarantine.v1")
        defaults.set(true, forKey: "lessonSession.corrupted.v1")
        let sessionManager = SessionManager(
            persistenceManager: PersistenceManager(inMemory: true),
            preferencesManager: preferences
        )

        try sessionManager.clearSession()

        XCTAssertNil(defaults.data(forKey: "lessonSession"))
        XCTAssertNil(defaults.data(forKey: "lessonSession.quarantine.v1"))
        XCTAssertNil(defaults.object(forKey: "lessonSession.corrupted.v1"))
    }

    func test_loadLessonSession_whenQuarantineCopyFails_stagesBlockingMarkerBeforePreservingRawBytes() throws {
        let storage = FaultInjectingLessonSessionPersistenceDataStore()
        let corruptData = Data("corrupt-before-quarantine".utf8)
        storage.dataByField[.active] = corruptData
        storage.failNextMutation(of: .quarantine)
        let manager = PreferencesManager(
            userDefaults: defaults,
            lessonSessionDataStore: storage
        )

        XCTAssertThrowsError(try manager.loadLessonSession()) { error in
            XCTAssertEqual(
                error as? LessonSessionPersistenceError,
                .corruptedSessionQuarantined
            )
        }

        XCTAssertTrue(storage.markerIsSet)
        XCTAssertEqual(storage.dataByField[.active], corruptData)
        XCTAssertNil(storage.dataByField[.quarantine])
    }

    func test_loadLessonSession_whenMarkerStagingFails_keepsCorruptRawBytesAndBlocksLegacyReplacement() throws {
        let storage = FaultInjectingLessonSessionPersistenceDataStore()
        let corruptData = Data("marker-staging-failure".utf8)
        storage.dataByField[.active] = corruptData
        storage.failNextMutation(of: .marker)
        let manager = PreferencesManager(
            userDefaults: defaults,
            lessonSessionDataStore: storage
        )

        XCTAssertThrowsError(try manager.loadLessonSession())
        XCTAssertFalse(storage.markerIsSet)
        XCTAssertEqual(storage.dataByField[.active], corruptData)
        XCTAssertNil(storage.dataByField[.quarantine])

        XCTAssertThrowsError(
            try manager.saveLessonSession(
                LessonSessionSnapshot(
                    remainingAssignmentIDs: [42],
                    phase: .studying,
                    questionType: .meaning
                )
            )
        )
        XCTAssertNil(storage.dataByField[.active])
        XCTAssertEqual(storage.dataByField[.quarantine], corruptData)
        XCTAssertTrue(storage.markerIsSet)
    }

    func test_resetLessonSessionPersistence_whenPartialRemovalFails_retainsBlockingMarkerUntilRetryCompletes() throws {
        let storage = FaultInjectingLessonSessionPersistenceDataStore()
        storage.dataByField[.quarantine] = Data("quarantined".utf8)
        storage.markerIsSet = true
        storage.failNextMutation(of: .quarantine)
        let manager = PreferencesManager(
            userDefaults: defaults,
            lessonSessionDataStore: storage
        )

        XCTAssertThrowsError(try manager.resetLessonSessionPersistence()) { error in
            XCTAssertEqual(error as? LessonSessionPersistenceError, .resetFailed)
        }
        XCTAssertTrue(storage.markerIsSet)
        XCTAssertThrowsError(try manager.loadLessonSession())

        try manager.resetLessonSessionPersistence()

        XCTAssertFalse(storage.markerIsSet)
        XCTAssertNil(storage.dataByField[.active])
        XCTAssertNil(storage.dataByField[.quarantine])
        XCTAssertNil(try manager.loadLessonSession())
    }

    func test_resetLessonSessionPersistence_whenFinalMarkerRemovalFails_restoresQuarantineAndBlockingMarker() throws {
        let storage = FaultInjectingLessonSessionPersistenceDataStore()
        let quarantine = Data("quarantine-evidence".utf8)
        storage.dataByField[.quarantine] = quarantine
        storage.markerIsSet = true
        storage.failMutation(of: .marker, afterSuccessfulMutations: 1)
        let manager = PreferencesManager(
            userDefaults: defaults,
            lessonSessionDataStore: storage
        )

        XCTAssertThrowsError(try manager.resetLessonSessionPersistence()) { error in
            XCTAssertEqual(error as? LessonSessionPersistenceError, .resetFailed)
        }

        XCTAssertTrue(storage.markerIsSet)
        XCTAssertEqual(storage.dataByField[.quarantine], quarantine)
        XCTAssertThrowsError(try manager.loadLessonSession())
    }

    private func makeAssignment(
        id: Int,
        subjectID: Int,
        startedAt: Date?,
        srsStage: Int
    ) -> Assignment {
        Assignment(
            id: id,
            object: "assignment",
            url: "https://api.wanikani.com/v2/assignments/\(id)",
            dataUpdatedAt: nil,
            data: AssignmentData(
                createdAt: Date(timeIntervalSince1970: 1_700_000_000),
                subjectID: subjectID,
                subjectType: .kanji,
                srsStage: srsStage,
                unlockedAt: Date(timeIntervalSince1970: 1_710_000_000),
                startedAt: startedAt,
                availableAt: Date(timeIntervalSince1970: 1_723_014_400)
            )
        )
    }

    private func seedAvailableLessons(count: Int) {
        persistenceManager.saveAssignments((1...count).map {
            makeAssignment(id: $0, subjectID: 100 + $0, startedAt: nil, srsStage: 0)
        })
        subjectRepository.mockSubjects = (1...count).map {
            SubjectSnapshot(
                id: 100 + $0,
                object: "radical",
                characters: "\($0)",
                slug: "subject-\($0)",
                level: 1,
                meanings: [MeaningSnapshot(meaning: "Subject \($0)", primary: true, acceptedAnswer: true)],
                readings: []
            )
        }
    }

    private func makeStudySettings(batchSize: Int, dailyLimit: Int) -> StudySettingsSnapshot {
        StudySettingsSnapshot(
            pronunciationVoicePreference: .preferMasculine,
            lessonAudioAutoplay: true,
            reviewAudioAutoplay: false,
            extraStudyAudioAutoplay: false,
            lessonBatchSize: batchSize,
            maximumDailyLessons: dailyLimit,
            interleaveAdvancedLessons: true,
            reviewSRSUpdateIndicator: true,
            reviewPresentationOrder: .shuffled,
            notificationsEnabled: false,
            undoButtonEnabled: true,
            lastSyncDate: nil
        )
    }
}

private actor ControlledLessonSubjectRepository: SubjectRepositoryProtocol {
    private let subjects: [SubjectSnapshot]
    private var fetchContinuation: CheckedContinuation<Void, Never>?
    private var fetchWaiters: [CheckedContinuation<Void, Never>] = []
    private var didBeginFetch = false

    init(subjects: [SubjectSnapshot]) {
        self.subjects = subjects
    }

    func fetchSubject(id: Int) async throws -> SubjectSnapshot? {
        subjects.first { $0.id == id }
    }

    func fetchCachedSubjects(ids: [Int]) async throws -> [SubjectSnapshot] {
        subjects.filter { ids.contains($0.id) }
    }

    func fetchSubjects(ids: [Int]) async throws -> [SubjectSnapshot] {
        didBeginFetch = true
        let waiters = fetchWaiters
        fetchWaiters = []
        waiters.forEach { $0.resume() }
        await withCheckedContinuation { continuation in
            fetchContinuation = continuation
        }
        let requestedIDs = Set(ids)
        return subjects.filter { requestedIDs.contains($0.id) }
    }

    func waitForFetch() async {
        guard !didBeginFetch else { return }
        await withCheckedContinuation { continuation in
            fetchWaiters.append(continuation)
        }
    }

    func finishFetch() {
        fetchContinuation?.resume()
        fetchContinuation = nil
    }
}

private actor ControlledLessonStartNetworkClient: NetworkClient {
    private let startResponse: Any
    private let statusResponse: Any
    private let failsStartAfterRelease: Bool
    private var capturedEndpoints: [Endpoint] = []
    private var startContinuation: CheckedContinuation<Void, Never>?
    private var startWaiters: [CheckedContinuation<Void, Never>] = []

    init(
        startResponse: Any,
        statusResponse: Any,
        failsStartAfterRelease: Bool = false
    ) {
        self.startResponse = startResponse
        self.statusResponse = statusResponse
        self.failsStartAfterRelease = failsStartAfterRelease
    }

    func request<T: Decodable>(_ endpoint: Endpoint) async throws -> T {
        capturedEndpoints.append(endpoint)
        let response: Any
        if endpoint.path.hasSuffix("/start") {
            let waiters = startWaiters
            startWaiters = []
            waiters.forEach { $0.resume() }
            await withCheckedContinuation { continuation in
                startContinuation = continuation
            }
            if failsStartAfterRelease {
                throw NSError(
                    domain: "ControlledLessonStartNetworkClient.Transport",
                    code: -1005,
                    userInfo: [NSLocalizedDescriptionKey: "The connection was lost."]
                )
            }
            response = startResponse
        } else {
            response = statusResponse
        }

        guard let typedResponse = response as? T else {
            throw NSError(
                domain: "ControlledLessonStartNetworkClient",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Unexpected response type \(T.self)."]
            )
        }
        return typedResponse
    }

    func waitForStartRequest() async {
        guard startContinuation == nil else { return }
        await withCheckedContinuation { continuation in
            startWaiters.append(continuation)
        }
    }

    func finishStartRequest() {
        startContinuation?.resume()
        startContinuation = nil
    }

    func capturedPaths() -> [String] {
        capturedEndpoints.map(\.path)
    }
}

private final class FaultInjectingLessonSessionPersistenceDataStore:
    LessonSessionPersistenceDataStoring {
    var dataByField: [LessonSessionPersistenceField: Data] = [:]
    var markerIsSet = false
    private var successfulMutationsBeforeFailure: [LessonSessionPersistenceField: Int] = [:]

    func data(for field: LessonSessionPersistenceField) -> Data? {
        dataByField[field]
    }

    func isCorruptionMarked() -> Bool {
        markerIsSet
    }

    func replaceData(
        _ data: Data?,
        for field: LessonSessionPersistenceField
    ) -> Bool {
        guard consumeFailure(for: field) else { return false }
        dataByField[field] = data
        return dataByField[field] == data
    }

    func replaceCorruptionMarker(with isMarked: Bool) -> Bool {
        guard consumeFailure(for: .marker) else { return false }
        markerIsSet = isMarked
        return markerIsSet == isMarked
    }

    func failNextMutation(of field: LessonSessionPersistenceField) {
        failMutation(of: field, afterSuccessfulMutations: 0)
    }

    func failMutation(
        of field: LessonSessionPersistenceField,
        afterSuccessfulMutations: Int
    ) {
        successfulMutationsBeforeFailure[field] = max(afterSuccessfulMutations, 0)
    }

    private func consumeFailure(for field: LessonSessionPersistenceField) -> Bool {
        guard let remaining = successfulMutationsBeforeFailure[field] else { return true }
        if remaining > 0 {
            successfulMutationsBeforeFailure[field] = remaining - 1
            return true
        }
        successfulMutationsBeforeFailure[field] = nil
        return false
    }
}
