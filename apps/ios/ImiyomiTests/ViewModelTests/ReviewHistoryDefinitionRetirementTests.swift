import XCTest
import WaniKaniCore
@testable import WaniKani

@MainActor
final class ReviewHistoryDefinitionRetirementTests: XCTestCase {
    func test_closureRejectsAlreadyStartedSubjectBeforeAnyFollowOnRead() async throws {
        let started = expectation(description: "Definition subject held")
        let repository = HistoryReplayHeldDefinitionRepository(heldReads: [.subject], started: started)
        let route = HistoryReplayHeldDefinitionRoute(repository)
        var dismissals = 0
        let presentation = try route.activate { dismissals += 1 }
        let detail = presentation.makeSubjectDetailViewModel(202)
        let load = Task { await detail.load() }
        await fulfillment(of: [started], timeout: 1)

        _ = await route.lifecycle.closeAcquisitionAndDrain {
            XCTAssertTrue(presentation.viewModel.isRetired)
            XCTAssertEqual(detail.state, .unavailable)
            XCTAssertEqual(dismissals, 1)
        }
        // No SwiftUI task cancellation or sheet update occurs before release.
        await repository.release()
        await load.value
        assertNoContent(detail)
        let reads = await repository.recordedReads()
        XCTAssertEqual(reads, [.subject])
        await assertLateEntriesRefused(detail, presentation: presentation, route: route)
    }

    func test_closureRejectsHeldMaterialUsageProgressStatisticsAndRecursiveDefinitions() async throws {
        let started = expectation(description: "All definition enrichment held")
        started.expectedFulfillmentCount = 10
        let held: Set<HistoryReplayHeldDefinitionRepository.Read> = [
            .material, .usage, .progress, .statistics, .relations
        ]
        let repository = HistoryReplayHeldDefinitionRepository(heldReads: held, started: started)
        let route = HistoryReplayHeldDefinitionRoute(repository)
        let presentation = try route.activate()
        let detail = presentation.makeSubjectDetailViewModel(202)
        // SubjectDetailView forwards the same presentation factory recursively.
        let recursiveFactory = presentation.makeSubjectDetailViewModel
        let recursive = recursiveFactory(303)
        let first = Task { await detail.load() }
        let second = Task { await recursive.load() }
        await fulfillment(of: [started], timeout: 1)
        XCTAssertNotNil(detail.subject)
        XCTAssertNotNil(recursive.subject)
        let readsBeforeClosure = await repository.recordedReads()

        _ = await route.lifecycle.closeAcquisitionAndDrain {
            self.assertNoContent(detail)
            self.assertNoContent(recursive)
            XCTAssertTrue(presentation.viewModel.isRetired)
        }
        await repository.release()
        await first.value
        await second.value

        assertNoContent(detail)
        assertNoContent(recursive)
        let readsAfterClosure = await repository.recordedReads()
        XCTAssertEqual(readsAfterClosure, readsBeforeClosure)
        let unavailable = recursiveFactory(404)
        await unavailable.load()
        XCTAssertEqual(unavailable.state, .unavailable)
        XCTAssertEqual(route.detailIDs, [202, 303])
    }

    func test_missingHeldMaterialDoesNotStartSyncAfterClosure() async throws {
        let started = expectation(description: "Missing material held")
        let repository = HistoryReplayHeldDefinitionRepository(
            heldReads: [.material], started: started, returnsMissingMaterial: true
        )
        let route = HistoryReplayHeldDefinitionRoute(repository)
        let presentation = try route.activate()
        let detail = presentation.makeSubjectDetailViewModel(202)
        let load = Task { await detail.load() }
        await fulfillment(of: [started], timeout: 1)
        _ = await route.lifecycle.closeAcquisitionAndDrain {}
        await repository.release()
        await load.value

        assertNoContent(detail)
        let reads = await repository.recordedReads()
        XCTAssertFalse(reads.contains(.sync))
        XCTAssertEqual(reads.filter { $0 == .material }.count, 1)
    }

    func test_explicitRetirementClearsLoadedContentAndDoesNotRetainVisitedDefinitions() async throws {
        let repository = HistoryReplayHeldDefinitionRepository(
            heldReads: [], started: XCTestExpectation(description: "No held reads")
        )
        let route = HistoryReplayHeldDefinitionRoute(repository)
        let presentation = try route.activate()
        var discarded: SubjectDetailViewModel? = presentation.makeSubjectDetailViewModel(202)
        weak var weakDiscarded = discarded
        discarded = nil
        XCTAssertNil(weakDiscarded)
        let detail = presentation.makeSubjectDetailViewModel(303)
        await detail.load()
        XCTAssertNotNil(detail.studyMaterial)
        XCTAssertNotNil(detail.reviewStatistic)
        XCTAssertFalse(detail.usagePatterns.isEmpty)
        XCTAssertNotNil(detail.assignment)

        presentation.retire()
        assertNoContent(detail)
        XCTAssertTrue(route.lifecycle.isAcceptingEffects)
        await assertLateEntriesRefused(detail, presentation: presentation, route: route)
    }

    func test_defaultDetailRouteStillPublishesHeldEnrichmentAfterUnrelatedReplayCloses() async throws {
        let started = expectation(description: "Ordinary detail enrichment held")
        started.expectedFulfillmentCount = 4
        let repository = HistoryReplayHeldDefinitionRepository(
            heldReads: [.material, .usage, .progress, .statistics], started: started
        )
        let route = HistoryReplayHeldDefinitionRoute(repository)
        let presentation = try route.activate()
        let ordinary = route.makeDetail(202)
        let load = Task { await ordinary.load() }
        await fulfillment(of: [started], timeout: 1)
        _ = await route.lifecycle.closeAcquisitionAndDrain {}
        XCTAssertTrue(presentation.isRetired)
        await repository.release()
        await load.value

        XCTAssertEqual(ordinary.state, .loaded)
        XCTAssertEqual(ordinary.subject?.id, 202)
        XCTAssertEqual(ordinary.studyMaterial?.meaningNote, "Held notes")
        XCTAssertEqual(ordinary.usagePatterns.first?.name, "Held usage")
        XCTAssertEqual(ordinary.assignment?.subjectID, 202)
        XCTAssertEqual(ordinary.reviewStatistic?.subjectID, 202)
    }

    func test_editorSubjectHeldAcrossClosureCannotPublishOrStartMaterialReads() async throws {
        let started = expectation(description: "Editor subject held")
        let repository = HistoryReplayHeldDefinitionRepository(heldReads: [.subject], started: started)
        let route = HistoryReplayHeldDefinitionRoute(repository)
        let presentation = try route.activate()
        let detail = presentation.makeSubjectDetailViewModel(202)
        let load = Task { await detail.loadStudyMaterialEditor() }
        await fulfillment(of: [started], timeout: 1)
        _ = await route.lifecycle.closeAcquisitionAndDrain {}
        await repository.release()
        let loaded = await load.value

        XCTAssertFalse(loaded)
        assertNoContent(detail)
        let reads = await repository.recordedReads()
        XCTAssertEqual(reads, [.subject])
    }

    func test_heldDirectSaveDoesNotRepublishMaterialAfterClosure() async throws {
        let started = expectation(description: "Direct save held")
        let repository = HistoryReplayHeldDefinitionRepository(heldReads: [.write], started: started)
        let route = HistoryReplayHeldDefinitionRoute(repository)
        let presentation = try route.activate()
        let detail = presentation.makeSubjectDetailViewModel(202)
        await detail.load()
        let save = Task {
            await detail.saveStudyMaterial(meaningNote: "Edited", readingNote: nil, meaningSynonyms: [])
        }
        await fulfillment(of: [started], timeout: 1)
        _ = await route.lifecycle.closeAcquisitionAndDrain {}
        await repository.release()
        await save.value
        assertNoContent(detail)
    }

    private func assertNoContent(
        _ detail: SubjectDetailViewModel, file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertEqual(detail.state, .unavailable, file: file, line: line)
        XCTAssertNil(detail.subject, file: file, line: line)
        XCTAssertNil(detail.lastSyncDate, file: file, line: line)
        XCTAssertNil(detail.studyMaterial, file: file, line: line)
        XCTAssertTrue(detail.usagePatterns.isEmpty, file: file, line: line)
        XCTAssertNil(detail.selectedUsagePatternName, file: file, line: line)
        XCTAssertNil(detail.assignment, file: file, line: line)
        XCTAssertNil(detail.reviewStatistic, file: file, line: line)
        XCTAssertTrue(detail.componentSubjects.isEmpty, file: file, line: line)
        XCTAssertFalse(detail.isStudyMaterialLoading, file: file, line: line)
        XCTAssertFalse(detail.isUsagePatternsLoading, file: file, line: line)
        XCTAssertFalse(detail.isProgressLoading, file: file, line: line)
        XCTAssertFalse(detail.isStatisticsLoading, file: file, line: line)
    }

    private func assertLateEntriesRefused(
        _ detail: SubjectDetailViewModel, presentation: ReviewHistoryLessonReplayPresentation,
        route: HistoryReplayHeldDefinitionRoute
    ) async {
        let before = await route.repository.recordedReads()
        await detail.retry()
        await detail.retryStudyMaterial()
        await detail.retryUsagePatterns()
        await detail.retryProgress()
        await detail.retryStatistics()
        await detail.retryRelatedContent(.components)
        await detail.retryAdjacentContent()
        let editorLoaded = await detail.loadStudyMaterialEditor()
        XCTAssertFalse(editorLoaded)
        await detail.saveStudyMaterial(meaningNote: "Late", readingNote: nil, meaningSynonyms: [])
        await detail.retryStudyMaterialMutation()
        await detail.cancelStudyMaterialMutation()
        await detail.reconcileStudyMaterialMutation()
        presentation.savePosition(101)
        presentation.savePosition(nil)
        let unavailable = presentation.makeSubjectDetailViewModel(404)
        await unavailable.load()
        let after = await route.repository.recordedReads()
        XCTAssertEqual(after, before)
        XCTAssertTrue(route.bookmarkIDs.isEmpty)
        XCTAssertFalse(route.detailIDs.contains(404))
        assertNoContent(detail)
    }
}
