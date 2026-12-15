import Foundation
import Testing
@testable import WaniKani
@testable import WaniKaniCore

private struct FirstLessonsAdmissionAudioAssetProvider: FixtureSilentAudioAssetProviding {
    func url(filename _: String) throws -> URL {
        throw FixtureSilentAudioAssetError.writeFailed
    }
}

@MainActor
struct FixtureFirstLessonsAccountCoherenceTests {
    @Test("Ground display content resolves in actual Lessons without changing admitted account bytes")
    func groundDisplaySurvivesPickedSessionAndRootReconstruction() async throws {
        let runID = "first-lessons-ground-display-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let defaults = try #require(UserDefaults(suiteName: "WaniKani.Fixtures.Account.\(runID)"))
        let arguments = ["-UITesting", "-FixtureAccount", "-FixtureAccountAuthenticated",
                         "-FixtureAccountScenario", "newUserFirstLessons"]
        let environment = ["WANIKANI_UI_TESTING": "1", "WANIKANI_NETWORK_DENY_ALL": "1",
                           "WANIKANI_UI_TEST_RUN_ID": runID]
        #expect(NetworkRequestPolicy.resolved(arguments: arguments, environment: environment) == .denyAll)
        var originalAccount: HermeticFixtureAccountProjection?
        var originalEnvelope: Data?
        for reconstruction in 0...1 {
            if reconstruction == 1 { RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID) }
            let runtime = RootAppRuntime.make(arguments: arguments, environment: environment,
                makeProductionRuntime: {
                    preconditionFailure("Ground display must never construct production dependencies.")
                })
            let container = try #require(runtime.container as? UITestDashboardAppContainer)
            let store = try #require(container.accountProjection)
            let account = try await store.snapshot()
            let envelope = try #require(defaults.data(forKey: "FixtureAccount.confirmedProjection.v1"))
            if reconstruction == 0 {
                originalAccount = account
                originalEnvelope = envelope
            }
            #expect(account == originalAccount)
            #expect(envelope == originalEnvelope)
            #expect(account.subjects.count == 25 && account.assignments.count == 25)
            #expect(account.subjects.allSatisfy { $0.characters == nil && $0.amalgamationSubjectIDs.isEmpty })
            let repository = container.makeFixtureLessonSessionRepository()
            let available = try await repository.fetchAvailableLessonQueue()
            #expect(available.map(\.assignmentID) == Array(940001...940025))
            let ground = try #require(available.first { $0.subject.id == 930008 }?.subject)
            // This is the missing behavior the pre-wiring regression targets.
            // Infrastructure prevented both earlier attempts from executing it.
            try #require(ground.characters == "一")
            #expect(ground.acceptedMeanings == ["Ground"])
            #expect(ground.meaningMnemonic == nil)
            #expect(ground.amalgamationSubjectIDs == [950001, 950002, 950003])
            let examples = try await repository.fetchRelatedSubjects(ids: ground.amalgamationSubjectIDs)
            #expect(examples.map(\.id) == [950001, 950002, 950003])
            #expect(examples.map(\.characters) == ["一", "三", "上"].map(Optional.some))
            #expect(examples.map(\.primaryMeaning) == ["One", "Three", "Above"].map(Optional.some))
            #expect(examples.allSatisfy { $0.acceptedMeanings.isEmpty && $0.documentURL == nil })
            let lessons = container.makeLessonsViewModel()
            await lessons.load()
            if reconstruction == 0 {
                #expect(lessons.currentStudyContentNotice == nil)
                await lessons.loadLessonPicker()
                lessons.toggleLessonSelection(940008)
                #expect(await lessons.startPickedLessons())
            }
            #expect(lessons.state == .studying)
            #expect(lessons.currentSubject == ground)
            #expect(lessons.relatedExamples.map(\.id) == [950001, 950002, 950003])
            #expect(lessons.currentStudyContentNotice ==
                "Synthetic fixture example IDs, slugs, display level 1 and relationship order; not official API records. Display labels are not grading answers.")
            let saved = try #require(await repository.loadPersistedLessonSession())
            #expect(saved.remainingAssignmentIDs == [940008])
            #expect(saved.currentStudyAssignmentID == 940008)
            let today = container.makeDashboardViewModel()
            await today.load()
            #expect(today.lessonsCount == 15 && today.availableLessonsCount == 25)
            #expect(today.forecast?.availableReviewsCount == 0)
            #expect(container.browserSubjects == account.subjects)
            #expect(try await store.snapshot() == originalAccount)
            #expect(defaults.data(forKey: "FixtureAccount.confirmedProjection.v1") == originalEnvelope)
            let records = container.isolation.snapshot().records
            if reconstruction == 0 {
                // Loading and picking persist the local cursor, not account mutations.
                #expect(records.map(\.kind) == [.lessonSessionSave, .lessonSessionSave])
                #expect(records.map(\.targetID) == ["940001", "940008"].map(Optional.some))
                #expect(records.allSatisfy { $0.result == .succeeded && $0.payload["phase"] == "studying" })
                #expect(records.last?.payload["remainingAssignmentIDs"] == "940008")
            } else {
                #expect(records.isEmpty)
            }
            #expect(container.isolation.snapshot().externalRequests.isEmpty)
        }
    }

    enum AdmissionRefusalCase: String, CaseIterable, Sendable {
        case occupiedUnadmittedNamespace
        case explicitDiagnosticSelector
    }

    @Test("One local first-lesson completion consumes one allowance before and after reconstruction")
    func test_completeLesson_firstLessonsReconstruction_countsAcceptedStartOnce() async throws {
        let arguments = [
            "-UITesting", "-FixtureAccount", "-FixtureAccountAuthenticated",
            "-FixtureAccountScenario", "newUserFirstLessons"
        ]
        let selection = try HermeticFixtureAccountScenarioSelector.resolveExplicit(arguments: arguments)
        let selected = try #require(selection)
        try #require(selected.rawValue == "newUserFirstLessons")
        let runID = "first-lessons-allowance-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let defaults = try #require(UserDefaults(suiteName: "WaniKani.Fixtures.Account.\(runID)"))
        let environment = [
            "WANIKANI_UI_TEST_RUN_ID": runID, "WANIKANI_UI_TESTING": "1",
            "WANIKANI_NETWORK_DENY_ALL": "1"
        ]
        #expect(NetworkRequestPolicy.resolved(arguments: arguments, environment: environment) == .denyAll)
        var acceptedAccount: HermeticFixtureAccountProjection?
        var acceptedProfile: UITestFixtureStudyProfile?
        var acceptedProgress: ProgressSnapshot?
        var acceptedEnvelope: Data?
        var acceptedStarts: Data?
        var originalIsolation: FixtureIsolationBoundary?
        var originalRecords: [FixtureMutationRecord] = []

        for reconstruction in 0...1 {
            if reconstruction == 1 {
                RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
            }
            let runtime = RootAppRuntime.make(
                arguments: arguments, environment: environment,
                makeProductionRuntime: {
                    preconditionFailure("First-lessons allowance must never construct production dependencies.")
                }
            )
            let container = try #require(runtime.container as? UITestDashboardAppContainer)
            let store = try #require(container.accountProjection)
            let profile = try #require(container.studyProfile)
            try #require(profile.accountKind == "newUserFirstLessons")
            #expect(profile.studyDate == container.clock.date)
            let studyDate = profile.studyDate
            let repository = container.makeFixtureLessonSessionRepository(now: { studyDate })
            if reconstruction == 0 {
                let initialQueue = try await repository.fetchAvailableLessonQueue()
                try #require(initialQueue.count == 25)
                try #require(initialQueue.first?.assignmentID == 940001)
                let initialAllowance = try await repository.fetchDailyLessonAllowance()
                try #require(initialAllowance == 15)
                try #require(container.isolation.snapshot().records.isEmpty)
                // This is the declared local fixture response, not a live Start request.
                try await repository.completeLesson(assignmentID: 940001, startedAt: studyDate)
                acceptedAccount = try await store.snapshot()
                acceptedProfile = profile
                acceptedEnvelope = try #require(defaults.data(forKey: "FixtureAccount.confirmedProjection.v1"))
                acceptedStarts = try #require(defaults.data(forKey: "LessonSession.acceptedStarts.v1"))
                originalIsolation = container.isolation
                originalRecords = container.isolation.snapshot().records
                try #require(originalRecords.count == 1)
                let completion = try #require(originalRecords.first)
                #expect(completion.kind == .lessonCompletion)
                #expect(completion.targetID == "940001")
                #expect(completion.result == .succeeded)
            } else {
                #expect(try await store.snapshot() == acceptedAccount)
                #expect(profile == acceptedProfile)
                #expect(container.isolation.snapshot().records.isEmpty)
            }
            let account = try await store.snapshot()
            let acceptedAssignment = try #require(account.assignments.first { $0.id == 940001 })
            #expect(acceptedAssignment.subjectID == 930001)
            #expect(acceptedAssignment.subjectType == .radical)
            #expect(acceptedAssignment.srsStage == 1)
            #expect(acceptedAssignment.startedAt == studyDate)
            #expect(acceptedAssignment.unlockedAt == studyDate)
            #expect(acceptedAssignment.availableAt == nil)
            #expect(acceptedAssignment.passedAt == nil)
            #expect(acceptedAssignment.burnedAt == nil)
            #expect(account.reviews.isEmpty)
            #expect(account.lastFullSyncDate == nil)
            let beforeReads = container.isolation.snapshot().records
            let availableQueue = try await repository.fetchAvailableLessonQueue()
            #expect(availableQueue.map(\.assignmentID) == Array(940002...940025))
            #expect(availableQueue.map(\.subject.id) == Array(930002...930025))
            #expect(try await repository.fetchDailyLessonAllowance() == 14)
            let progress = container.makeProgressOverviewViewModel()
            await progress.load()
            let snapshot = try #require(progress.snapshot)
            #expect(progress.state == .loaded)
            let lessonDay = profile.calendar.startOfDay(for: studyDate)
            #expect(snapshot.activityByDay == [lessonDay: ProgressDailyActivity(reviews: 0, lessons: 1)])
            #expect(snapshot.assignments == account.assignments)
            #expect(snapshot.hasReviewStatisticHistory == false)
            #expect(snapshot.lastSyncDate == nil)
            if reconstruction == 0 {
                acceptedProgress = snapshot
            } else {
                #expect(snapshot == acceptedProgress)
            }
            #expect(try await store.snapshot() == acceptedAccount)
            #expect(defaults.data(forKey: "FixtureAccount.confirmedProjection.v1") == acceptedEnvelope)
            #expect(defaults.data(forKey: "LessonSession.acceptedStarts.v1") == acceptedStarts)
            #expect(container.isolation.snapshot().records == beforeReads)
            #expect(originalIsolation?.snapshot().records == originalRecords)
            #expect(container.isolation.snapshot().externalRequests.isEmpty)
            #expect(originalIsolation?.snapshot().externalRequests.isEmpty == true)
        }
    }

    @Test("First-lessons admission rejects preserved or diagnostic namespaces before writes",
          arguments: AdmissionRefusalCase.allCases)
    func test_makeValidatedContainer_firstLessonsRefusal_preservesEntireNamespace(
        _ refusal: AdmissionRefusalCase
    ) throws {
        var arguments = [
            "-UITesting", "-FixtureAccount", "-FixtureAccountAuthenticated",
            "-FixtureAccountScenario", "newUserFirstLessons"
        ]
        let selection = try HermeticFixtureAccountScenarioSelector.resolveExplicit(arguments: arguments)
        let selected = try #require(selection)
        try #require(selected.rawValue == "newUserFirstLessons")
        let scenario = try #require(FixtureAccountScenario(rawValue: selected.rawValue))
        let runID = "first-lessons-admission-\(refusal.rawValue)-\(UUID().uuidString)"
        let suite = "WaniKani.Fixtures.Account.\(runID)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        try #require(defaults.persistentDomain(forName: suite)?.isEmpty != false)
        if refusal == .occupiedUnadmittedNamespace {
            defaults.setPersistentDomain([
                "scenario": "newUserFirstLessons",
                "LessonSession.snapshot": Data([0xFF, 0x00, 0x5A, 0x81]),
                "LessonSession.seedDayAnchor": Date(timeIntervalSince1970: 1_736_956_500),
                "AdmissionContract.unrelatedString": "Synthetic preserved first-lessons namespace"
            ], forName: suite)
        } else {
            // This namespace stays fresh: occupied-state refusal cannot mask a
            // missing ordinary-selector restriction on this representative case.
            arguments += ["-UITestScenario", UITestScenario.newFreeUser.rawValue]
        }
        let before = defaults.persistentDomain(forName: suite) ?? [:]
        if refusal == .occupiedUnadmittedNamespace {
            try #require(before.count == 4)
            try #require(defaults.data(forKey: "LessonSession.snapshot") == Data([0xFF, 0x00, 0x5A, 0x81]))
        } else {
            try #require(before.isEmpty)
        }
        let beforeBytes = before.compactMapValues { $0 as? Data }
        try #require(defaults.object(forKey: "FixtureAccount.confirmedProjection.v1") == nil)
        let isolation = FixtureIsolationBoundary()
        do {
            _ = try UITestDashboardFixture.makeValidatedContainer(
                for: .newFreeUser, fixtureScenario: scenario,
                isolation: isolation, fixtureRunID: runID, arguments: arguments,
                audioAssetProvider: FirstLessonsAdmissionAudioAssetProvider()
            )
            Issue.record("First-lessons admission must reject \(refusal.rawValue) before writes.")
        } catch UITestFixtureAccountProjectionStore.StoreError.accountAdmissionUnavailable {
            // Neither case contains an admitted profile that could mismatch.
        } catch {
            Issue.record("Expected accountAdmissionUnavailable, received \(error).")
        }
        let after = defaults.persistentDomain(forName: suite) ?? [:]
        #expect(Set(after.keys) == Set(before.keys))
        #expect(NSDictionary(dictionary: after).isEqual(NSDictionary(dictionary: before)))
        #expect(after.compactMapValues { $0 as? Data } == beforeBytes)
        #expect(isolation.snapshot().externalRequests.isEmpty)
        #expect(isolation.snapshot().records.isEmpty)
    }

    @Test("Synthetic first lessons agree across actual root readers, refresh and reconstruction")
    func firstLessonsAccountSurvivesRefreshAndRootReconstruction() async throws {
        // Independent local-policy literals, not official API identities or lesson order.
        let names = [
            "Barb", "Big", "Construction", "Cross", "Drop", "Enter", "Fins", "Ground",
            "Gun", "Lid", "Mountain", "Mouth", "Nine", "Person", "Power", "Prison",
            "River", "Seven", "Slide", "Stick", "Sun", "Toe", "Tree", "Two", "Woman"
        ]
        let subjectIDs = [
            930001, 930002, 930003, 930004, 930005, 930006, 930007, 930008, 930009,
            930010, 930011, 930012, 930013, 930014, 930015, 930016, 930017, 930018,
            930019, 930020, 930021, 930022, 930023, 930024, 930025
        ]
        let assignmentIDs = [
            940001, 940002, 940003, 940004, 940005, 940006, 940007, 940008, 940009,
            940010, 940011, 940012, 940013, 940014, 940015, 940016, 940017, 940018,
            940019, 940020, 940021, 940022, 940023, 940024, 940025
        ]
        let runID = "first-lessons-readers-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let defaults = try #require(UserDefaults(suiteName: "WaniKani.Fixtures.Account.\(runID)"))
        let arguments = [
            "-UITesting", "-FixtureAccount", "-FixtureAccountAuthenticated",
            "-FixtureAccountScenario", "newUserFirstLessons"
        ]
        let environment = [
            "WANIKANI_UI_TEST_RUN_ID": runID, "WANIKANI_UI_TESTING": "1",
            "WANIKANI_NETWORK_DENY_ALL": "1"
        ]
        #expect(NetworkRequestPolicy.resolved(arguments: arguments, environment: environment) == .denyAll)
        // Root currently fatalErrors for an unknown selector. This existing throwing
        // boundary keeps the unsupported baseline bounded, then permits actual-root proof.
        let selection = try HermeticFixtureAccountScenarioSelector.resolveExplicit(arguments: arguments)
        let selected = try #require(selection)
        #expect(selected.rawValue == "newUserFirstLessons")
        var originalAccount: HermeticFixtureAccountProjection?
        var originalProfile: UITestFixtureStudyProfile?
        var originalProgress: ProgressSnapshot?
        var originalEnvelope: Data?

        for reconstruction in 0...1 {
            if reconstruction == 1 {
                RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
            }
            let runtime = RootAppRuntime.make(
                arguments: arguments, environment: environment,
                makeProductionRuntime: {
                    preconditionFailure("First-lessons readers must never construct production dependencies.")
                }
            )
            let container = try #require(runtime.container as? UITestDashboardAppContainer)
            let store = try #require(container.accountProjection)
            let profile = try #require(container.studyProfile)
            let account = try await store.snapshot()
            let envelope = try #require(defaults.data(forKey: "FixtureAccount.confirmedProjection.v1"))
            #expect(profile.accountKind == "newUserFirstLessons")
            #expect(profile.studyDate == container.clock.date)
            #expect(profile.calendar.identifier == .gregorian)
            #expect(profile.calendar.timeZone == .gmt)
            #expect(account.currentLevel == 1)
            #expect(account.subjects.count == 25)
            #expect(account.assignments.count == 25)
            #expect(Set(account.subjects.map(\.id)).count == 25)
            #expect(Set(account.assignments.map(\.id)).count == 25)
            let subjects = account.subjects.sorted { $0.id < $1.id }
            let assignments = account.assignments.sorted { $0.id < $1.id }
            #expect(subjects.map(\.id) == subjectIDs)
            #expect(subjects.map(\.primaryMeaning) == names.map(Optional.some))
            #expect(subjects.map(\.slug) == names.map { $0.lowercased() })
            #expect(subjects.allSatisfy { $0.object == "radical" && $0.level == 1 })
            // Unprovided material is fixture policy, never proof of official absence.
            #expect(subjects.allSatisfy {
                $0.lessonPosition == nil && $0.characters == nil && $0.characterImages.isEmpty
                    && $0.meaningMnemonic == nil && $0.readingMnemonic == nil
                    && $0.readings.isEmpty && $0.amalgamationSubjectIDs.isEmpty
            })
            for (subject, name) in zip(subjects, names) {
                #expect(subject.meanings == [MeaningSnapshot(meaning: name, primary: true, acceptedAnswer: true)])
            }
            #expect(assignments.map(\.id) == assignmentIDs)
            #expect(assignments.map(\.subjectID) == subjectIDs)
            #expect(assignments.allSatisfy {
                $0.subjectType == .radical && $0.srsStage == 0 && !$0.hidden
                    && $0.unlockedAt == profile.studyDate && $0.startedAt == nil
                    && $0.availableAt == nil && $0.passedAt == nil && $0.burnedAt == nil
            })
            #expect(account.reviews.isEmpty)
            #expect(account.lastFullSyncDate == nil)
            #expect(container.dashboardAssignments == account.assignments)
            #expect(container.summary.data.lessons.flatMap(\.subjectIDs).sorted() == subjectIDs)
            #expect(container.summary.data.reviews.isEmpty)
            #expect(container.summary.data.nextReviewsAt == nil)
            if reconstruction == 0 {
                originalAccount = account
                originalProfile = profile
                originalEnvelope = envelope
            } else {
                #expect(account == originalAccount)
                #expect(profile == originalProfile)
                #expect(envelope == originalEnvelope)
            }

            let today = container.makeDashboardViewModel()
            let progress = container.makeProgressOverviewViewModel()
            let catalog = container.makeSubjectCatalogViewModel()
            let extra = container.makeExtraStudyViewModel()
            let fixedDate = container.clock.date
            let lessonRepository = container.makeFixtureLessonSessionRepository(now: { fixedDate })
            for read in 0...1 {
                if read == 0 {
                    await today.load()
                    await progress.load()
                } else {
                    await today.refresh()
                    await progress.refresh()
                }
                await catalog.load(level: 1)
                await extra.load(now: fixedDate)
                #expect(today.state == .loaded)
                #expect(today.refreshErrorMessage == nil)
                #expect(today.availableLessonsCount == 25)
                #expect(today.lessonsCount == 15)
                #expect(today.lessonRecommendationGuidance == "15 recommended today · 25 available in Advanced. An unfinished session resumes first.")
                #expect(today.forecast?.availableReviewsCount == 0)
                #expect(today.forecast?.hourlyReviews.isEmpty == true)
                #expect(today.forecast?.nextReviewsAt == nil)
                #expect(today.assignmentForecast?.availableNowCount == 0)
                #expect(today.assignmentForecast?.dailyReviews.allSatisfy {
                    $0.incomingCount == 0 && $0.cumulativeCount == 0
                } == true)
                #expect(today.progress?.currentLevel == 1)
                #expect(today.progress?.radicalProgress == DashboardItemProgress(passed: 0, total: 25))
                #expect(today.progress?.kanjiProgress == .empty)
                #expect(today.progress?.vocabularyProgress == .empty)
                #expect(today.progress?.srsStageCounts == .empty)
                #expect(today.progress?.reviewsCompletedToday == 0)
                #expect(today.progress?.reviewsCompletedPreviousDay == 0)
                #expect(today.extraStudyState == .loaded(.empty))

                #expect(progress.state == .loaded)
                #expect(progress.errorMessage == nil)
                let snapshot = try #require(progress.snapshot)
                #expect(snapshot.currentLevel == 1)
                #expect(snapshot.subjects.sorted { $0.id < $1.id } == subjects)
                #expect(snapshot.assignments == account.assignments)
                #expect(snapshot.currentLevelProgress.radicals == ProgressItemCount(completed: 0, total: 25))
                #expect(snapshot.currentLevelProgress.kanji == .empty)
                #expect(snapshot.currentLevelProgress.vocabulary == .empty)
                #expect(snapshot.activityByDay.isEmpty)
                #expect(snapshot.daysStudied == 0)
                #expect(snapshot.periodSummaries[.allTime]?.completed == 0)
                #expect(snapshot.srsCategories.values.allSatisfy { $0.total == 0 })
                #expect(snapshot.hasReviewStatisticHistory == false)
                #expect(snapshot.criticalItems.isEmpty)
                #expect(snapshot.lastSyncDate == nil)
                #expect(progress.heatMapViewModel.calendar.identifier == profile.calendar.identifier)
                #expect(progress.heatMapViewModel.calendar.timeZone == profile.calendar.timeZone)
                if reconstruction == 0 && read == 0 {
                    originalProgress = snapshot
                } else {
                    #expect(snapshot == originalProgress)
                }

                #expect(catalog.state == .loaded)
                #expect(catalog.subjects.sorted { $0.id < $1.id } == subjects)
                #expect(catalog.subjects.allSatisfy { $0.catalogState == .inLessons })
                #expect(catalog.lastSyncDate == nil)
                #expect(extra.state == .loaded)
                #expect(extra.snapshot == .empty)
                let availableQueue = try await lessonRepository.fetchAvailableLessonQueue()
                #expect(availableQueue.count == 25)
                #expect(availableQueue.map(\.assignmentID) == assignmentIDs)
                #expect(availableQueue.map(\.subject.id) == subjectIDs)
                #expect(availableQueue.map(\.subject.primaryMeaning) == names.map(Optional.some))
                let settings = await lessonRepository.fetchStudySettings()
                #expect(settings.lessonBatchSize == 5)
                #expect(settings.maximumDailyLessons == 15)
                #expect(try await lessonRepository.fetchDailyLessonAllowance() == 15)
                let batch = try await lessonRepository.fetchLessonQueue()
                #expect(batch.map(\.assignmentID) == Array(assignmentIDs.prefix(5)))
                #expect(try await store.snapshot() == account)
                #expect(defaults.data(forKey: "FixtureAccount.confirmedProjection.v1") == originalEnvelope)
            }
            let reviews = container.makeReviewsViewModel()
            await reviews.load()
            #expect(reviews.state == .empty)
            #expect(try await store.snapshot() == account)
            #expect(defaults.data(forKey: "FixtureAccount.confirmedProjection.v1") == originalEnvelope)
            let accountMutationKinds: Set<FixtureMutationKind> = [
                .authenticationLogin, .authenticationLogout, .settingsSave,
                .lessonCompletion, .reviewSubmission, .studyMaterialUpdate,
                .assignmentResurrection, .communityCreateTopic, .communityReply,
                .communityEdit, .communityLike, .communityBookmark
            ]
            #expect(container.isolation.snapshot().records.filter {
                accountMutationKinds.contains($0.kind)
            }.isEmpty)
            #expect(container.isolation.snapshot().externalRequests.isEmpty)
        }
    }
}
